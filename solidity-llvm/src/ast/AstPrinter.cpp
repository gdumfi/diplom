#include "solc/ast/AST.h"

// структурная печать дерева с отступами — для отладочного режима --ast-dump.
// печатаем то, что реально лежит в узлах: вид узла и, если sema уже отработала,
// выведенный тип и результат разрешения имени (вид символа, номер ячейки)

namespace solc::ast {

namespace {

void indent(std::ostream& os, int depth) {
    for (int i = 0; i < depth; ++i) os << "  ";
}

// " : uint256" после sema; до sema поле пустое и ничего не печатается
void printType(const Expr& e, std::ostream& os) {
    if (e.resolvedType) os << " : " << typeKindName(e.resolvedType->kind);
}

const char* resolutionName(IdentExpr::Resolution r) {
    switch (r) {
        case IdentExpr::Resolution::Unresolved: return "unresolved";
        case IdentExpr::Resolution::StateVar:   return "state";
        case IdentExpr::Resolution::Param:      return "param";
        case IdentExpr::Resolution::Local:      return "local";
        case IdentExpr::Resolution::Function:   return "function";
        case IdentExpr::Resolution::Builtin:    return "builtin";
    }
    return "?";
}

void printExpr(const Expr& e, std::ostream& os, int depth);

// необязательный дочерний узел с подписью роли (cond/then/else и т.п.)
void printChild(const char* role, const ExprPtr& e, std::ostream& os, int depth) {
    if (!e) return;
    indent(os, depth);
    os << role << ":\n";
    printExpr(*e, os, depth + 1);
}

void printExpr(const Expr& e, std::ostream& os, int depth) {
    indent(os, depth);
    switch (e.kind) {
        case ExprKind::NumberLit:
            os << "NumberLit " << static_cast<const NumberLit&>(e).text;
            printType(e, os);
            os << '\n';
            return;
        case ExprKind::BoolLit:
            os << "BoolLit " << (static_cast<const BoolLit&>(e).value ? "true" : "false");
            printType(e, os);
            os << '\n';
            return;
        case ExprKind::Ident: {
            const auto& id = static_cast<const IdentExpr&>(e);
            os << "Ident " << id.name;
            printType(e, os);
            if (id.resolvedKind != IdentExpr::Resolution::Unresolved) {
                os << " [" << resolutionName(id.resolvedKind);
                if (id.resolvedSlot >= 0) os << ", slot " << id.resolvedSlot;
                os << ']';
            }
            os << '\n';
            return;
        }
        case ExprKind::Binary: {
            const auto& b = static_cast<const BinaryExpr&>(e);
            os << "Binary '" << binOpName(b.op) << '\'';
            printType(e, os);
            os << '\n';
            printExpr(*b.lhs, os, depth + 1);
            printExpr(*b.rhs, os, depth + 1);
            return;
        }
        case ExprKind::Unary: {
            const auto& u = static_cast<const UnaryExpr&>(e);
            os << "Unary '" << unOpName(u.op) << '\'';
            printType(e, os);
            os << '\n';
            printExpr(*u.operand, os, depth + 1);
            return;
        }
        case ExprKind::Member: {
            const auto& m = static_cast<const MemberExpr&>(e);
            os << "Member ." << m.member;
            printType(e, os);
            os << '\n';
            printExpr(*m.base, os, depth + 1);
            return;
        }
        case ExprKind::Call: {
            const auto& c = static_cast<const CallExpr&>(e);
            os << "Call";
            printType(e, os);
            os << '\n';
            printChild("callee", c.callee, os, depth + 1);
            for (const auto& a : c.args) printChild("arg", a, os, depth + 1);
            return;
        }
        case ExprKind::LowLevelCall: {
            const auto& c = static_cast<const LowLevelCallExpr&>(e);
            os << (c.kind == LowLevelKind::DelegateCall ? "DelegateCall" : "LowLevelCall");
            printType(e, os);
            os << '\n';
            printChild("target", c.target, os, depth + 1);
            printChild("value", c.value, os, depth + 1);
            return;
        }
        case ExprKind::Index: {
            const auto& i = static_cast<const IndexExpr&>(e);
            os << "Index";
            printType(e, os);
            os << '\n';
            printChild("base", i.base, os, depth + 1);
            printChild("index", i.index, os, depth + 1);
            return;
        }
        case ExprKind::Cond: {
            const auto& c = static_cast<const CondExpr&>(e);
            os << "Cond";
            printType(e, os);
            os << '\n';
            printChild("cond", c.cond, os, depth + 1);
            printChild("then", c.thenE, os, depth + 1);
            printChild("else", c.elseE, os, depth + 1);
            return;
        }
    }
}

void printStmt(const Stmt& s, std::ostream& os, int depth);

void printBlock(const char* role, const std::vector<StmtPtr>& stmts,
                std::ostream& os, int depth) {
    indent(os, depth);
    os << role << ":\n";
    for (const auto& st : stmts) printStmt(*st, os, depth + 1);
}

void printStmt(const Stmt& s, std::ostream& os, int depth) {
    indent(os, depth);
    switch (s.kind) {
        case StmtKind::VarDecl: {
            const auto& v = static_cast<const VarDeclStmt&>(s);
            os << "VarDecl " << (v.inferred ? "var" : typeKindName(v.type.kind))
               << ' ' << v.name << '\n';
            if (v.init) printExpr(*v.init, os, depth + 1);
            return;
        }
        case StmtKind::Assign: {
            const auto& a = static_cast<const AssignStmt&>(s);
            os << "Assign";
            if (a.compound) os << " '" << binOpName(*a.compound) << "='";
            os << '\n';
            printExpr(*a.target, os, depth + 1);
            printExpr(*a.value, os, depth + 1);
            return;
        }
        case StmtKind::If: {
            const auto& i = static_cast<const IfStmt&>(s);
            os << "If\n";
            printChild("cond", i.cond, os, depth + 1);
            printBlock("then", i.thenBlock, os, depth + 1);
            if (!i.elseBlock.empty()) printBlock("else", i.elseBlock, os, depth + 1);
            return;
        }
        case StmtKind::Return: {
            const auto& r = static_cast<const ReturnStmt&>(s);
            os << "Return\n";
            if (r.value) printExpr(*r.value, os, depth + 1);
            return;
        }
        case StmtKind::Require:
            os << "Require\n";
            printExpr(*static_cast<const RequireStmt&>(s).cond, os, depth + 1);
            return;
        case StmtKind::Expr:
            os << "ExprStmt\n";
            printExpr(*static_cast<const ExprStmt&>(s).expr, os, depth + 1);
            return;
        case StmtKind::Throw:
            os << "Throw\n";
            return;
        case StmtKind::Placeholder:
            os << "Placeholder\n";
            return;
        case StmtKind::Selfdestruct:
            os << "Selfdestruct\n";
            printExpr(*static_cast<const SelfdestructStmt&>(s).recipient, os, depth + 1);
            return;
    }
}

void printParams(const std::vector<Param>& params, std::ostream& os) {
    os << '(';
    for (size_t i = 0; i < params.size(); ++i) {
        if (i) os << ", ";
        os << typeKindName(params[i].type.kind) << ' ' << params[i].name;
    }
    os << ')';
}

}  // namespace

void dumpTree(const ContractDecl& c, std::ostream& os) {
    os << "ContractDecl " << c.name << '\n';
    for (const auto& v : c.stateVars) {
        indent(os, 1);
        os << "StateVar " << v.name << " : " << typeKindName(v.type.kind);
        if (v.storageSlot >= 0) os << " [slot " << v.storageSlot << ']';
        os << '\n';
    }
    for (const auto& m : c.modifiers) {
        indent(os, 1);
        os << "ModifierDecl " << m.name;
        printParams(m.params, os);
        os << '\n';
        for (const auto& st : m.body.stmts) printStmt(*st, os, 2);
    }
    for (const auto& f : c.functions) {
        indent(os, 1);
        os << "FunctionDecl " << f.name;
        printParams(f.params, os);
        if (f.returnType) os << " returns " << typeKindName(f.returnType->kind);
        os << '\n';
        for (const auto& st : f.body.stmts) printStmt(*st, os, 2);
    }
}

}  // namespace solc::ast

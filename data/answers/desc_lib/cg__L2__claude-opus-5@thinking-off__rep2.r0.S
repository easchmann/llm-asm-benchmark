        .text
        .globl cg
        .type cg,@function

        .set NX,-48
        ...

cg:
        pushq %rbp
        movq %rsp,%rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq $200,%rsp

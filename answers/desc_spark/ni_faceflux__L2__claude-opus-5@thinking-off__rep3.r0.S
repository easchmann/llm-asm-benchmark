.text
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq  %rsp, %rbp
    subq  $712, %rsp

    movq  %rdi, S_N(%rbp)
    movsd %xmm0, S_TINY(%rbp)
    movsd %xmm1, S_SDENS(%rbp)
    movsd %xmm2, S_SPRES(%rbp)
    movsd %xmm3, S_CVISC(%rbp)
    movq  %rcx, S_HYB(%rbp)
    movq  %rdx, %r14
    movq  %r8,  %r15
    movq  %rdi, %r12
    movq  $-1,  %rbx
    leaq  112(%rsi), %rdi
.Lcell:
    ... flat ...
    ... recon ...
    cmpq $0, %rbx
    jl   .Lstoreprev
    ... face ...
.Lstoreprev:
    /* copy QP -> PREV */
    xorl %eax,%eax
.Lcp:
    movsd S_QP(%rbp,%rax), %xmm0
    movsd %xmm0, S_PREV(%rbp,%rax)
    addq $8,%rax
    cmpq $56,%rax
    jb .Lcp
    addq $56, %rdi
    incq %rbx
    cmpq %r12, %rbx
    jle .Lcell
    /* done */

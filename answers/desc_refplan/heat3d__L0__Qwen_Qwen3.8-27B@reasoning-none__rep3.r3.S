    .text
    .globl heat3d
    .p2align 4

    .section .rodata
    .align 32
.Lq0125:
    .quad 0x3FC0000000000000

    .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .Lq0125(%rip), %ymm15

    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %rsi, %r14
    movq    %r14, %rax
    salq    $3, %rax
    imulq   %r14, %rax
    movq    %rax, %rbp
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %rbx
    shlq    $1, %rdi
    movq    %rdi, %r15

.Lhs:
    testq   %r15, %r15
    jle     .Lfin

    movq    $1, %r8
.Li:
    leaq    -1(%r14), %rax
    cmpq    %rax, %r8
    jge     .Lend_i

    movq    $1, %r9
.Lj:
    leaq    -1(%r14), %rax
    cmpq    %rax, %r9
    jge     .Lend_j

    movq    %r8, %rax
    imulq   %r14, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    movq    %r9, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    addq    %rax, %rcx

    movq    %r12, %rax
    addq    %rcx, %rax
    movq    %rax, -8(%rsp)
    movq    %r13, %r11
    addq    %rcx, %r11

    movq    $1, %r10
.Lk:
    leaq    -1(%r14), %rax
    cmpq    %rax, %r10
    jge     .Lend_k

    movq    -8(%rsp), %rax
    movq    %r10, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax
    movsd   (%rax), %xmm0

    movq    %rax, %rcx
    addq    %rbp, %rcx
    movsd   (%rcx), %xmm1

    movq    %rax, %rcx
    subq    %rbp, %rcx
    movsd   (%rcx), %xmm2

    movq    %rax, %rcx
    addq    %rbx, %rcx
    movsd   (%rcx), %xmm3

    movq    %rax, %rcx
    subq    %rbx, %rcx
    movsd   (%rcx), %xmm4

    movq    %rax, %rcx
    addq    $8, %rcx
    movsd   (%rcx), %xmm5

    movq    %rax, %rcx
    subq    $8, %rcx
    movsd   (%rcx), %xmm6

    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    subsd   %xmm1, %xmm7
    mulsd   .Lq0125(%rip), %xmm7

    movsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    mulsd   .Lq0125(%rip), %xmm1
    addsd   %xmm7, %xmm1

    movsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    subsd   %xmm2, %xmm7
    mulsd   .Lq0125(%rip), %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm0, %xmm7

    movq    %r11, %rax
    addq    %rcx, %rax
    movsd   %xmm7, (%rax)

    incq    %r10
    jmp     .Lk
.Lend_k:
.Lend_j:
    incq    %r9
    jmp     .Lj
.Lend_i:
    xchgq   %r12, %r13
    decq    %r15
    jmp     .Lhs
.Lfin:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

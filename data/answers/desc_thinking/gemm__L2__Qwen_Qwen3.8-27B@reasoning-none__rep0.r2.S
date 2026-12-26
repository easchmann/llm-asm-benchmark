    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp
    movsd   %xmm8,  0(%rsp)
    movsd   %xmm9,  8(%rsp)
    movsd   %xmm10, 16(%rsp)
    movsd   %xmm11, 24(%rsp)

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9
    movq    %rcx, %r15
    movq    %r8,  %r10
    movq    %r9,  %r11

    xorq    %rax, %rax

.Lloop_i:
    cmpq    %r12, %rax
    jge     .Lend_i

    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r10, %rbx, 8), %rbx

    movq    %rax, %r12
    imulq   %r13, %r12
    leaq    (%r15, %r12, 8), %r12

    xorq    %rcx, %rcx

.Lloop_j:
    cmpq    %r13, %rcx
    jge     .Lend_j

    xorpd   %xmm10, %xmm10
    xorq    %rdx, %rdx

.Lloop_k:
    cmpq    %r14, %rdx
    jge     .Lend_k

    movsd   (%rbx, %rdx, 8), %xmm11

    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    movsd   (%r11, %rax, 8), %xmm12

    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10

    incq    %rdx
    jmp     .Lloop_k

.Lend_k:
    leaq    (%r12, %rcx, 8), %rax
    movsd   (%rax), %xmm11
    mulsd   %xmm10, %xmm12
    mulsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, (%rax)

    incq    %rcx
    jmp     .Lloop_j

.Lend_j:
    incq    %rax
    jmp     .Lloop_i

.Lend_i:
    movsd   0(%rsp),  %xmm8
    movsd   8(%rsp),  %xmm9
    movsd   16(%rsp), %xmm10
    movsd   24(%rsp), %xmm11
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits

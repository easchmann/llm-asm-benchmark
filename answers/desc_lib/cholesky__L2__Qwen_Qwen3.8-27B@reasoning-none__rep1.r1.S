    .text
    .globl cholesky
    .p2align 4

# long cholesky(long n, double *A)
# rdi = n, rsi = A

cholesky:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r12
    movq    %rsi, %r13

    cmpq    $0, %r12
    jle     .done_ok

    xorq    %r14, %r14

.L_outer:
    cmpq    %r12, %r14
    jge     .done_ok

    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rbx

    leaq    (%rbx, %r14, 8), %rax

    movsd   (%rax), %xmm0

    cmpq    $0, %r14
    je      .after_sum_diag

    xorpd   %xmm1, %xmm1
    xorq    %r15, %r15

.L_sum_diag:
    cmpq    %r14, %r15
    jge     .end_sum_diag
    leaq    (%rbx, %r15, 8), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r15
    jmp     .L_sum_diag

.end_sum_diag:
    subsd   %xmm1, %xmm0

.after_sum_diag:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .not_pd

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    leaq    1(%r14), %r15
    cmpq    %r12, %r15
    jge     .next_outer

.L_j_loop:
    cmpq    %r12, %r15
    jge     .next_outer

    movq    %r15, %rdx
    imulq   %r12, %rdx
    leaq    (%r13, %rdx, 8), %rdi

    leaq    (%rdi, %r14, 8), %rax
    movsd   (%rax), %xmm0
    movq    %rax, %rcx

    cmpq    $0, %r14
    je      .after_sum_row

    xorpd   %xmm1, %xmm1
    xorq    %rdx, %rdx

.L_sum_row:
    cmpq    %r14, %rdx
    jge     .end_sum_row
    leaq    (%rdi, %rdx, 8), %rax
    leaq    (%rbx, %rdx, 8), %rsi
    movsd   (%rax), %xmm2
    movsd   (%rsi), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    incq    %rdx
    jmp     .L_sum_row

.end_sum_row:
    subsd   %xmm1, %xmm0
    leaq    (%rbx, %r14, 8), %rax
    movsd   (%rax), %xmm3
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx)

.after_sum_row:
    leaq    (%rbx, %r14, 8), %rax
    movsd   (%rax), %xmm3
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx)

    incq    %r15
    jmp     .L_j_loop

.next_outer:
    incq    %r14
    jmp     .L_outer

.not_pd:
    leaq    1(%r14), %rax
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.done_ok:
    xorl    %eax, %eax
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

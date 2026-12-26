    .text

    /*
     * Compute X = Y * Z.
     *
     * pp, qq, rr are registers holding the matrix dimensions:
     *     Y is pp x rr, Z is rr x qq, and X is pp x qq.
     * xx, yy, zz are registers or stack locations containing the
     * base addresses of X, Y, and Z.
     */
    .macro MATMUL pp, qq, rr, xx, yy, zz
    movq    \xx, %r13
    movq    \yy, %r14
    movq    \zz, %r12
    xorl    %ebx, %ebx
    movq    \qq, %r10
    andq    $-4, %r10

.Lmm_row\@:
    /* Clear the current output row. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lmm_zero_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm_zero_scalar\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm_zero_vector\@

.Lmm_zero_scalar\@:
    cmpq    \qq, %rax
    jge     .Lmm_zero_done\@
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm_zero_scalar\@

.Lmm_zero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lmm_k_loop\@:
    cmpq    \rr, %rbp
    jge     .Lmm_row_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm_j_vector\@:
    cmpq    %r10, %rax
    jge     .Lmm_j_scalar\@
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm_j_vector\@

.Lmm_j_scalar\@:
    cmpq    \qq, %rax
    jge     .Lmm_k_done\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm_j_scalar\@

.Lmm_k_done\@:
    incq    %rbp
    leaq    (%r15,\qq,8), %r15
    jmp     .Lmm_k_loop\@

.Lmm_row_done\@:
    incq    %rbx
    leaq    (%r13,\qq,8), %r13
    leaq    (%r14,\rr,8), %r14
    cmpq    \pp, %rbx
    jl      .Lmm_row\@
    .endm

    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B: ni x nk times nk x nj. */
    MATMUL  %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D: nj x nm times nm x nl. */
    MATMUL  %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F: ni x nj times nj x nl. */
    MATMUL  %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits

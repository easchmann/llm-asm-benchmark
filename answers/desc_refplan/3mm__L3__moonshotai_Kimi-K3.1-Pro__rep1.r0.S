    .text
    .globl  mm3
    .type   mm3, @function

    /*
     * Compute X = Y * Z.
     *
     * preg: row count of X/Y
     * rreg: shared inner dimension
     * qreg: column count of X/Z
     * xptr, yptr, zptr: operand forms for X, Y, and Z
     *
     * rbx = i, rbp = k, rax = j
     * r13 = current X row, r14 = current Y row
     * r15 = current Z row, r12 = Z base
     * r10 = q rounded down to a multiple of 4
     * r11 = q * 8, the X/Z row stride in bytes
     */
    .macro  MM3_PRODUCT preg, rreg, qreg, xptr, yptr, zptr
    movq    \xptr, %r13
    movq    \yptr, %r14
    movq    \zptr, %r12

    movq    \qreg, %r10
    andq    $-4, %r10
    movq    \qreg, %r11
    shlq    $3, %r11

    xorl    %ebx, %ebx
.Lmm3_row_\@:
    movq    %r12, %r15

    /* Clear the current output row. */
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
.Lmm3_zero_vector_\@:
    cmpq    %r10, %rax
    jae     .Lmm3_zero_scalar_\@
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector_\@
.Lmm3_zero_scalar_\@:
    cmpq    \qreg, %rax
    jae     .Lmm3_zero_done_\@
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar_\@

.Lmm3_zero_done_\@:
    xorl    %ebp, %ebp
.Lmm3_k_test_\@:
    cmpq    \rreg, %rbp
    jae     .Lmm3_row_done_\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax

.Lmm3_j_vector_\@:
    cmpq    %r10, %rax
    jae     .Lmm3_j_scalar_\@
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_j_vector_\@

.Lmm3_j_scalar_\@:
    cmpq    \qreg, %rax
    jae     .Lmm3_k_done_\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_j_scalar_\@

.Lmm3_k_done_\@:
    incq    %rbp
    addq    %r11, %r15
    jmp     .Lmm3_k_test_\@

.Lmm3_row_done_\@:
    addq    %r11, %r13
    movq    \rreg, %rax
    shlq    $3, %rax
    addq    %rax, %r14

    incq    %rbx
    cmpq    \preg, %rbx
    jb      .Lmm3_row_\@
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack arguments after the six pushes:
     *   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F
     *   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
     */

    /* E = A * B: ni by nk times nk by nj. */
    MM3_PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D: nj by nm times nm by nl. */
    MM3_PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F: ni by nj times nj by nl. */
    MM3_PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits

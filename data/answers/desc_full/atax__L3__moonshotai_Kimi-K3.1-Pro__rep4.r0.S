    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    /*
     * System V arguments:
     *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
     *
     * First pass: tmp[i] = dot(A[i, :], x).
     * rdx advances through A; r11 is the current x pointer; r10 is
     * the number of columns left in the current row.
     */
    xorl    %eax, %eax                  /* i = 0 */

.Ltmp_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rcx, %r11
    movq    %rsi, %r10

    /* Process 16 columns per iteration, using four accumulators. */
.Ltmp_vec16:
    cmpq    $16, %r10
    jb      .Ltmp_after16

    vmovupd 0(%rdx), %ymm4
    vmulpd  0(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rdx), %ymm5
    vmulpd  32(%r11), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rdx), %ymm6
    vmulpd  64(%r11), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rdx), %ymm7
    vmulpd  96(%r11), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rdx
    addq    $128, %r11
    subq    $16, %r10
    jmp     .Ltmp_vec16

.Ltmp_after16:
    cmpq    $8, %r10
    jb      .Ltmp_after8

    vmovupd 0(%rdx), %ymm4
    vmulpd  0(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rdx), %ymm5
    vmulpd  32(%r11), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $64, %rdx
    addq    $64, %r11
    subq    $8, %r10

.Ltmp_after8:
    cmpq    $4, %r10
    jb      .Ltmp_reduce

    vmovupd 0(%rdx), %ymm4
    vmulpd  0(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %r10

.Ltmp_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* At most three scalar columns remain. */
.Ltmp_scalar:
    testq   %r10, %r10
    jz      .Ltmp_store

    vmovsd  0(%rdx), %xmm1
    vmulsd  0(%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdx
    addq    $8, %r11
    decq    %r10
    jmp     .Ltmp_scalar

.Ltmp_store:
    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltmp_row

    /* Restore rdx to the original base of A. */
    movq    %rdi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    subq    %rax, %rdx

    /* y is output-only, so initialize every element to zero. */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %r11
    movq    %rsi, %r10

.Lzero_vec4:
    cmpq    $4, %r10
    jb      .Lzero_scalar

    vmovupd %ymm0, 0(%r11)
    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lzero_vec4

.Lzero_scalar:
    testq   %r10, %r10
    jz      .Lzero_done

    vmovsd  %xmm0, 0(%r11)
    addq    $8, %r11
    decq    %r10
    jmp     .Lzero_scalar

.Lzero_done:
    /*
     * Second pass: y += A[i, j] * tmp[i].
     * Iterating over rows keeps both A and y accesses contiguous.
     */
    xorl    %eax, %eax                  /* i = 0 */

.Ly_row:
    vbroadcastsd (%r9,%rax,8), %ymm4
    movq    %r8, %r11
    movq    %rsi, %r10

.Ly_vec16:
    cmpq    $16, %r10
    jb      .Ly_after16

    vmovupd 0(%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  0(%r11), %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)

    vmovupd 32(%rdx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  32(%r11), %ymm1, %ymm1
    vmovupd %ymm1, 32(%r11)

    vmovupd 64(%rdx), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  64(%r11), %ymm2, %ymm2
    vmovupd %ymm2, 64(%r11)

    vmovupd 96(%rdx), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  96(%r11), %ymm3, %ymm3
    vmovupd %ymm3, 96(%r11)

    addq    $128, %rdx
    addq    $128, %r11
    subq    $16, %r10
    jmp     .Ly_vec16

.Ly_after16:
    cmpq    $8, %r10
    jb      .Ly_after8

    vmovupd 0(%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  0(%r11), %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)

    vmovupd 32(%rdx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  32(%r11), %ymm1, %ymm1
    vmovupd %ymm1, 32(%r11)

    addq    $64, %rdx
    addq    $64, %r11
    subq    $8, %r10

.Ly_after8:
    cmpq    $4, %r10
    jb      .Ly_scalar

    vmovupd 0(%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  0(%r11), %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)

    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %r10

.Ly_scalar:
    testq   %r10, %r10
    jz      .Ly_row_done

    vmovsd  0(%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  0(%r11), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r11)

    addq    $8, %rdx
    addq    $8, %r11
    decq    %r10
    jmp     .Ly_scalar

.Ly_row_done:
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ly_row

    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits

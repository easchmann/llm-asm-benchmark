/* mvt: x1 = x1 + A*y_1, x2 = x2 + A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V argument registers:
 *   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
 *
 * Strategy: one pass over the rows of A.  For row i:
 *   - x1[i] += dot(A[i][:], y_1)          (vectorized dot product)
 *   - x2[:] += y_2[i] * A[i][:]           (vectorized axpy accumulate,
 *                                          which yields x2 += A^T y_2)
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx                      /* keep %rbx (callee-saved) */

    movq    %rdi, %rax
    andq    $-4, %rax                 /* n4 = n rounded down to multiple of 4 */

    xorq    %r10, %r10                /* i = 0 */
.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone

    /* r11 = &A[i*n] (current row) */
    movq    %r10, %r11
    imulq   %rdi, %r11
    leaq    (%r9,%r11,8), %r11

    /* ---------- x1[i] += row . y_1 ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0       /* 4-wide accumulator */
    xorq    %rbx, %rbx                /* j = 0 */
.Ldot_vec:
    cmpq    %rax, %rbx
    jge     .Ldot_hsum
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm0, %xmm1     /* horizontal sum -> xmm0 low */
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_tail:                            /* remaining n&3 elements */
    cmpq    %rdi, %rbx
    jge     .Ldot_done
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rbx
    jmp     .Ldot_tail
.Ldot_done:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0   /* x1[i] += sum */
    vmovsd  %xmm0, (%rsi,%r10,8)

    /* ---------- x2[:] += y_2[i] * row[:] ---------- */
    vbroadcastsd (%r8,%r10,8), %ymm2  /* splat y_2[i] */
    xorq    %rbx, %rbx                /* j = 0 */
.Laxpy_vec:
    cmpq    %rax, %rbx
    jge     .Laxpy_tail
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdx,%rbx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rbx,8)
    addq    $4, %rbx
    jmp     .Laxpy_vec
.Laxpy_tail:                           /* remaining n&3 elements */
    cmpq    %rdi, %rbx
    jge     .Laxpy_done
    vmovsd  (%r8,%r10,8), %xmm2       /* y_2[i] */
    vmulsd  (%r11,%rbx,8), %xmm2, %xmm1
    vaddsd  (%rdx,%rbx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rbx,8)
    addq    $1, %rbx
    jmp     .Laxpy_tail
.Laxpy_done:

    addq    $1, %r10                  /* i++ */
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits

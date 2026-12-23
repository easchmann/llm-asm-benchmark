/* atax: y = A^T * (A * x)
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Only caller-saved registers are used; the stack is never touched.
 */

    .text
    .globl atax
    .type atax, @function

atax:
    /* r11 = n rounded down to a multiple of 4 (end of vector part) */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* ---- clear y (initial contents undefined) ---- */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %r10, %r10                  /* j = 0 */
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scalar
    vmovupd %ymm4, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow
    vmovsd  %xmm4, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lclear_scalar

    /* ---- row loop: rdi rows remaining, rdx = row pointer, r9 = tmp + i ---- */
.Lrow:
    testq   %rdi, %rdi
    jle     .Ldone

    /* dot product s = sum_j A[i][j] * x[j], four partial sums in ymm0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10                  /* j = 0 */
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1        /* A[i][j..j+3] */
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1 /* * x[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_reduce:
    /* fold the four lanes into one scalar in xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm0, (%r9)                /* tmp[i] = s */
    vbroadcastsd (%r9), %ymm3           /* s in all four lanes */

    /* y[j] += A[i][j] * s for all j */
    xorq    %r10, %r10                  /* j = 0 */
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm1        /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm1, %ymm1         /* * s */
    vmovupd (%r8,%r10,8), %ymm2         /* y[j..j+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec

.Lupd_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_scalar

.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx         /* advance to next row: 8*n bytes */
    addq    $8, %r9                     /* next tmp[i] */
    decq    %rdi
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits

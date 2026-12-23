/*
 * atax: y = A^T * (A * x)
 *
 * System V AMD64 ABI:
 *   rdi = m (rows), rsi = n (cols)
 *   rdx = A (m*n, row-major), rcx = x (n), r8 = y (n), r9 = tmp (m)
 *
 * Only caller-saved registers are used, so nothing is saved/restored and the
 * stack is never touched.  All vector loads/stores are unaligned (arrays are
 * only guaranteed 8-byte alignment).  AVX (256-bit) is used; no AVX-512.
 */

    .text
    .globl atax
    .type atax, @function
atax:
    /* r11 = n & ~3 : number of columns handled by SIMD */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* ----------------------- clear y ----------------------- */
    xorl    %r10d, %r10d                 /* j = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2          /* zero vector */
.Lclr_v:
    cmpq    %r11, %r10                   /* while (j < n&~3) */
    jge     .Lclr_v_end
    vmovupd %ymm2, (%r8,%r10,8)          /* y[j..j+3] = 0 */
    addq    $4, %r10
    jmp     .Lclr_v
.Lclr_v_end:
.Lclr_s:
    cmpq    %rsi, %r10                   /* while (j < n) */
    jge     .Lclr_s_end
    vmovsd  %xmm2, (%r8,%r10,8)          /* y[j] = 0 */
    addq    $1, %r10
    jmp     .Lclr_s
.Lclr_s_end:

    /* ----------------------- row loop ---------------------- */
    .p2align 4
.Lrow:
    testq   %rdi, %rdi                   /* rows left? */
    jle     .Ldone

    /* tmp[i] = sum_j A[i][j] * x[j]  */
    vxorpd  %ymm0, %ymm0, %ymm0          /* 4 lane accumulators */
    xorl    %r10d, %r10d                 /* j = 0 */
.Ldot_v:
    cmpq    %r11, %r10                   /* j < n&~3 ? */
    jge     .Ldot_v_end
    vmovupd (%rdx,%r10,8), %ymm2         /* A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm3         /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_v
.Ldot_v_end:
    /* horizontal reduction of the four lanes into xmm0 */
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0          /* 2 lanes left */
    vpermilpd $1, %xmm0, %xmm3           /* swap the two lanes */
    vaddsd  %xmm3, %xmm0, %xmm0          /* scalar sum now in xmm0 */
.Ldot_s:
    cmpq    %rsi, %r10                   /* j < n ? */
    jge     .Ldot_s_end
    vmovsd  (%rdx,%r10,8), %xmm2         /* A[i][j] */
    vmovsd  (%rcx,%r10,8), %xmm3         /* x[j] */
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_s
.Ldot_s_end:
    vmovsd  %xmm0, (%r9)                 /* tmp[i] = s */
    vbroadcastsd (%r9), %ymm5            /* s in all four lanes */

    /* y[j] += A[i][j] * tmp[i]  */
    xorl    %r10d, %r10d                 /* j = 0 */
.Laxpy_v:
    cmpq    %r11, %r10
    jge     .Laxpy_v_end
    vmovupd (%rdx,%r10,8), %ymm2         /* A[i][j..j+3] */
    vmulpd  %ymm5, %ymm2, %ymm2          /* * s */
    vaddpd  (%r8,%r10,8), %ymm2, %ymm3   /* + y[j..j+3] */
    vmovupd %ymm3, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Laxpy_v
.Laxpy_v_end:
.Laxpy_s:
    cmpq    %rsi, %r10
    jge     .Laxpy_s_end
    vmovsd  (%rdx,%r10,8), %xmm2         /* A[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2          /* * s  (xmm0 = s) */
    vaddsd  (%r8,%r10,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Laxpy_s
.Laxpy_s_end:

    leaq    (%rdx,%rsi,8), %rdx          /* next row of A */
    addq    $8, %r9                      /* next tmp element */
    decq    %rdi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits

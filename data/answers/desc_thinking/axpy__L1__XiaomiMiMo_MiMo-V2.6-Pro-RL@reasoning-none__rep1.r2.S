    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    .cfi_startproc

    /* System V AMD64 ABI calling convention:
       n: rdi (long)
       a: xmm0 (double)
       x: rsi (const double *)
       y: rdx (double *)                                    */

    testq   %rdi, %rdi              /* n <= 0? -> done */
    jle     .Ldone

    /* Broadcast a into ymm4 */
    vbroadcastsd %xmm0, %ymm4

    cmpq    $8, %rdi
    jb      .Lscalar                /* n < 8 -> handle via scalar loop */

    /* --- vectorized main loop: 8 doubles per iteration (AVX2/FMA) --- */
    movq    %rdi, %rcx
    shrq    $3, %rcx                /* rcx = n / 8 */
.Lvloop:
    vmovupd (%rsi), %ymm0           /* load x[i..i+7] */
    vmovupd (%rdx), %ymm1           /* load y[i..i+7]  */
    vfmadd231pd %ymm0, %ymm4, %ymm1 /* ymm1 = a*x + y */
    vmovupd %ymm1, (%rdx)           /* store y */
    addq    $64, %rsi               /* advance x pointer */
    addq    $64, %rdx               /* advance y pointer */
    subq    $1, %rcx
    jnz     .Lvloop

    /* --- remaining elements (n % 8) --- */
    movq    %rdi, %rcx
    andq    $7, %rcx                /* rcx = n % 8 */
    jz      .Ldone

.Lscalar:
    /* rcx holds the number of remaining elements */
    vzeroupper                      /* clean-up before using legacy XMM ops */
.Lsloop:
    movsd   (%rsi), %xmm0
    movsd   (%rdx), %xmm1
    mulsd   %xmm2, %xmm0            /* a * x[i]   (a kept in xmm2) */
    addsd   %xmm1, %xmm0            /* + y[i] */
    movsd   %xmm0, (%rdx)           /* store y[i] */
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jnz     .Lsloop

.Ldone:
    ret

    .cfi_endproc
    .size   axpy, .-axpy

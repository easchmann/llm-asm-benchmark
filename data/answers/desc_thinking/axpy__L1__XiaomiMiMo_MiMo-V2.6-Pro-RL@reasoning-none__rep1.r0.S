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

    testq   %rdi, %rdi              /* n <= 0? */
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm4       /* broadcast a into ymm4 */

    cmpq    $8, %rdi
    jb      .Lscalar                /* n < 8 -> scalar tail */

    /* --- vectorized main loop: 8 doubles per iteration (AVX2) --- */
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

    /* --- remaining elements --- */
    movq    %rdi, %rcx
    andq    $7, %rcx                /* rcx = n % 8 */
    jz      .Ldone
    /* fall through to scalar loop */

.Lscalar:
    /* rcx holds the number of remaining elements */
.Lsloop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vfmadd231sd %xmm0, %xmm4, %xmm1 /* xmm1 = a*x + y */
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jnz     .Lsloop

.Ldone:
    vzeroupper
    ret

    .cfi_endproc
    .size   axpy, .-axpy

/* AXPY: y = a*x + y
 * void axpy(long n, double a, const double *x, double *y)
 * x86-64, System V ABI, AVX2 (no AVX-512)
 */

.section .text
.global axpy
.type axpy, @function
axpy:
    /* %rdi = n, %rsi = x, %rdx = y, %xmm0 = a */
    vbroadcastsd %xmm0, %ymm0          /* broadcast a to all 4 lanes of ymm0 */

    mov     %rdi, %rcx                 /* %rcx = n */
    shr     $2, %rcx                   /* %rcx = n/4 (vector iterations) */
    xor     %rax, %rax                 /* %rax = element index (0,4,8,...) */

    test    %rcx, %rcx
    jz      .Lscalar                   /* if n<4, skip vector loop */

.Lvector:
    vmovupd (%rsi, %rax, 8), %ymm1     /* load 4 doubles from x */
    vmulpd  %ymm1, %ymm0, %ymm1        /* multiply by a */
    vaddpd  (%rdx, %rax, 8), %ymm1, %ymm1  /* add y */
    vmovupd %ymm1, (%rdx, %rax, 8)     /* store result to y */

    add     $4, %rax
    dec     %rcx
    jnz     .Lvector

.Lscalar:
    and     $3, %rdi                   /* %rdi = n % 4 (remainder) */
    mov     %rdi, %rcx                 /* %rcx = remainder count */
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi, %rax, 8), %xmm1     /* load x[i] */
    mulsd   %xmm0, %xmm1               /* xmm1 *= a (low 64 bits of ymm0) */
    addsd   (%rdx, %rax, 8), %xmm1     /* xmm1 += y[i] */
    movsd   %xmm1, (%rdx, %rax, 8)     /* store y[i] */

    inc     %rax
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy

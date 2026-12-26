/* axpy.S - computes y = a*x + y for double precision vectors */
/* void axpy(long n, double a, const double *x, double *y) */

.section .text
.globl axpy
.type axpy, @function
axpy:
    /* System V AMD64 calling convention:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (double *)
     *   xmm0 = a (double)
     */

    /* Broadcast scalar a to all four lanes of ymm0.
     * Low 64 bits (xmm0) still hold a for the scalar loop. */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n rounded down to a multiple of 4 */
    mov %rdi, %rax
    and $-4, %rax

    /* rcx = element index i, starts at 0 */
    xor %rcx, %rcx

    /* ---------- Vector loop: 4 doubles per iteration ---------- */
    test %rax, %rax
    jz .Lscalar

.Lvector:
    vmovupd (%rsi, %rcx, 8), %ymm1          /* load x[i..i+3] */
    vmulpd %ymm0, %ymm1, %ymm1              /* ymm1 = a * x[i..i+3] */
    vaddpd (%rdx, %rcx, 8), %ymm1, %ymm1    /* ymm1 += y[i..i+3] */
    vmovupd %ymm1, (%rdx, %rcx, 8)          /* store y[i..i+3] */

    add $4, %rcx
    cmp %rax, %rcx
    jl .Lvector

    /* ---------- Scalar loop: remaining 0..3 elements ---------- */
.Lscalar:
    cmp %rdi, %rcx
    jge .Ldone

.Lscalar_loop:
    vmovsd (%rsi, %rcx, 8), %xmm1           /* load x[i] */
    vmulsd %xmm0, %xmm1, %xmm1              /* xmm1 = a * x[i] */
    vaddsd (%rdx, %rcx, 8), %xmm1, %xmm1    /* xmm1 += y[i] */
    vmovsd %xmm1, (%rdx, %rcx, 8)           /* store y[i] */

    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

    /* ---------- Clean up and return ---------- */
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy

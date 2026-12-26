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
    vbroadcastsd ymm0, xmm0

    /* rax = n rounded down to a multiple of 4 */
    mov rax, rdi
    and rax, -4

    /* rcx = element index i, starts at 0 */
    xor rcx, rcx

    /* ---------- Vector loop: 4 doubles per iteration ---------- */
    test rax, rax
    jz .Lscalar

.Lvector:
    vmovupd ymm1, [rsi + rcx*8]          /* load x[i..i+3] */
    vmulpd  ymm1, ymm1, ymm0             /* ymm1 = a * x[i..i+3] */
    vaddpd  ymm1, ymm1, [rdx + rcx*8]    /* ymm1 += y[i..i+3] */
    vmovupd [rdx + rcx*8], ymm1          /* store y[i..i+3] */

    add rcx, 4
    cmp rcx, rax
    jl .Lvector

    /* ---------- Scalar loop: remaining 0..3 elements ---------- */
.Lscalar:
    cmp rcx, rdi
    jge .Ldone

.Lscalar_loop:
    vmovsd xmm1, [rsi + rcx*8]           /* load x[i] */
    vmulsd xmm1, xmm1, xmm0              /* xmm1 = a * x[i] */
    vaddsd xmm1, xmm1, [rdx + rcx*8]     /* xmm1 += y[i] */
    vmovsd [rdx + rcx*8], xmm1           /* store y[i] */

    inc rcx
    cmp rcx, rdi
    jl .Lscalar_loop

    /* ---------- Clean up and return ---------- */
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy

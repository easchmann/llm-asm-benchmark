.section .text
.globl axpy
.type axpy, @function
axpy:
    /* Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (const double*)
     *   RDX = y (double*)
     */

    /* Broadcast scalar 'a' from XMM0 to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Vector loop counter: n / 4 */
    mov %rdi, %rcx
    shr $2, %rcx                  /* rcx = n >> 2 */

    /* Remainder counter: n % 4 */
    mov %rdi, %r8
    and $3, %r8                   /* r8 = n & 3 */

    /* ---------- Vector loop (AVX2, 4 doubles per iteration) ---------- */
    test %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    /* Load 4 doubles from x */
    vmovupd (%rsi), %ymm1
    /* ymm1 = a * x */
    vmulpd %ymm0, %ymm1, %ymm1
    /* Load 4 doubles from y */
    vmovupd (%rdx), %ymm2
    /* ymm2 = a*x + y */
    vaddpd %ymm1, %ymm2, %ymm2
    /* Store result to y */
    vmovupd %ymm2, (%rdx)

    /* Advance pointers by 32 bytes (4 * 8) */
    add $32, %rsi
    add $32, %rdx

    dec %rcx
    jnz .Lvector_loop

    /* ---------- Scalar remainder loop (SSE2, 1 double per iteration) ---------- */
.Lscalar_loop:
    test %r8, %r8
    jz .Ldone

.Lscalar_loop_body:
    /* Load one double from x */
    vmovsd (%rsi), %xmm1
    /* xmm1 = a * x (scalar multiply, a still in xmm0) */
    vmulsd %xmm0, %xmm1, %xmm1
    /* Load one double from y */
    vmovsd (%rdx), %xmm2
    /* xmm2 = a*x + y */
    vaddsd %xmm1, %xmm2, %xmm2
    /* Store result to y */
    vmovsd %xmm2, (%rdx)

    /* Advance pointers by 8 bytes */
    add $8, %rsi
    add $8, %rdx

    dec %r8
    jnz .Lscalar_loop_body

.Ldone:
    ret

.size axpy, .-axpy

.text
.globl axpy
.type axpy, @function
axpy:
    /*
     * System V AMD64 ABI register mapping:
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (const double*)
     *   RDX = y (double*)
     */

    /* Element index, starts at 0 */
    xor %rax, %rax

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Vector loop counter: rcx = n / 4 */
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    /* Load 4 doubles from x */
    vmovupd (%rsi, %rax, 8), %ymm1
    /* Load 4 doubles from y */
    vmovupd (%rdx, %rax, 8), %ymm2
    /* ymm1 = a * x */
    vmulpd %ymm0, %ymm1, %ymm1
    /* ymm2 = a*x + y */
    vaddpd %ymm1, %ymm2, %ymm2
    /* Store 4 doubles to y */
    vmovupd %ymm2, (%rdx, %rax, 8)

    /* Advance index by 4 elements */
    add $4, %rax
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    /* Process remaining 0-3 elements scalarly */
    cmp %rdi, %rax
    jge .Lend

.Lscalar_loop:
    /* Load one double from x */
    vmovsd (%rsi, %rax, 8), %xmm1
    /* xmm1 = a * x (XMM0 still holds original scalar a) */
    vmulsd %xmm0, %xmm1, %xmm1
    /* xmm1 = a*x + y */
    vaddsd (%rdx, %rax, 8), %xmm1, %xmm1
    /* Store one double to y */
    vmovsd %xmm1, (%rdx, %rax, 8)

    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Lend:
    /* Clean up upper YMM state for caller */
    vzeroupper
    ret

.size axpy, .-axpy

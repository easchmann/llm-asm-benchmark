.section .text
.globl axpy
.type axpy, @function
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* rax = n rounded down to a multiple of 4 */
    mov     rax, rdi
    and     rax, -4

    /* broadcast a to all four lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    /* element index i = 0 */
    xor     rcx, rcx

    /* -------- vector loop: 4 doubles per iteration -------- */
.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop

    vmovupd ymm1, [rsi + rcx*8]        /* load x[i..i+3] */
    vmulpd  ymm1, ymm1, ymm0           /* ymm1 = x * a */
    vaddpd  ymm1, ymm1, [rdx + rcx*8]  /* ymm1 += y[i..i+3] */
    vmovupd [rdx + rcx*8], ymm1        /* store result */

    add     rcx, 4
    jmp     .Lvector_loop

    /* -------- scalar loop: remaining 0..3 elements -------- */
.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Ldone

    vmovsd  xmm1, [rsi + rcx*8]        /* load x[i] */
    vmulsd  xmm1, xmm1, xmm0           /* xmm1 = x * a (low lane of xmm0) */
    vaddsd  xmm1, xmm1, [rdx + rcx*8]  /* xmm1 += y[i] */
    vmovsd  [rdx + rcx*8], xmm1        /* store result */

    inc     rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy

.section .text
.globl axpy
.type axpy, @function
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* rax = n rounded down to a multiple of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* broadcast a to all four lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* element index i = 0 */
    xorq    %rcx, %rcx

    /* -------- vector loop: 4 doubles per iteration -------- */
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1        /* load x[i..i+3] */
    vmulpd  %ymm1, %ymm0, %ymm1         /* ymm1 = x * a */
    vaddpd  %ymm1, (%rdx,%rcx,8), %ymm1 /* ymm1 += y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)        /* store result */

    addq    $4, %rcx
    jmp     .Lvector_loop

    /* -------- scalar loop: remaining 0..3 elements -------- */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1        /* load x[i] */
    vmulsd  %xmm1, %xmm0, %xmm1         /* xmm1 = x * a (low lane of xmm0) */
    vaddsd  %xmm1, (%rdx,%rcx,8), %xmm1 /* xmm1 += y[i] */
    vmovsd  %xmm1, (%rdx,%rcx,8)        /* store result */

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    /* System V args:
       rdi = n, xmm0 = alpha, xmm1 = beta,
       rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y            */

    mov     rax, rdi
    and     rax, -4                 /* columns handled by the vector loop */
    xor     r10, r10                /* r10 = row index i */

.Lrow:
    vxorpd  ymm2, ymm2, ymm2        /* accumulator for A * x */
    vxorpd  ymm3, ymm3, ymm3        /* accumulator for B * x */
    xor     r11, r11                /* r11 = column index j */

    test    rax, rax
    jz      .Lreduce

.Lvec:
    vmovupd ymm4, [rsi + r11*8]     /* A[i][j..j+3] */
    vmovupd ymm5, [r8  + r11*8]     /* x[j..j+3]    */
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm4
    vmovupd ymm4, [rdx + r11*8]     /* B[i][j..j+3] */
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm4
    add     r11, 4
    cmp     r11, rax
    jl      .Lvec

.Lreduce:
    /* horizontal sum of ymm2 -> xmm2[0] */
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vunpckhpd   xmm4, xmm2, xmm2
    vaddpd  xmm2, xmm2, xmm4
    /* horizontal sum of ymm3 -> xmm3[0] */
    vextractf128 xmm5, ymm3, 1
    vaddpd  xmm3, xmm3, xmm5
    vunpckhpd   xmm5, xmm3, xmm3
    vaddpd  xmm3, xmm3, xmm5

    mov     r11, rax                /* remaining scalar columns */
    cmp     r11, rdi
    jge     .Ldone

.Lscalar:
    vmovsd  xmm4, [rsi + r11*8]     /* A[i][j] */
    vmulsd  xmm4, xmm4, [r8 + r11*8]
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  xmm5, [rdx + r11*8]     /* B[i][j] */
    vmulsd  xmm5, xmm5, [r8 + r11*8]
    vaddsd  xmm3, xmm3, xmm5
    inc     r11
    cmp     r11, rdi
    jl      .Lscalar

.Ldone:
    vmovsd  [rcx + r10*8], xmm2     /* tmp[i] = (A*x)[i] */
    vmulsd  xmm4, xmm2, xmm0        /* alpha * (A*x)[i]  */
    vmulsd  xmm5, xmm3, xmm1        /* beta  * (B*x)[i]  */
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9  + r10*8], xmm4     /* y[i] = alpha*(A*x)[i] + beta*(B*x)[i] */

    lea     r11, [rdi*8]            /* row stride 8*n */
    add     rsi, r11                /* next row of A */
    add     rdx, r11                /* next row of B */
    inc     r10
    cmp     r10, rdi
    jl      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv

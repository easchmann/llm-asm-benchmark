.text
.globl gesummv
.type gesummv, @function

gesummv:
    /* rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
       xmm0 = alpha, xmm1 = beta */

    mov     rax, rdi
    and     rax, -4                 /* rax = n & -4, vector loop limit */

    xor     r10, r10                /* r10 = row index i */

.Louter:
    cmp     r10, rdi
    jge     .Lend

    vxorpd  ymm2, ymm2, ymm2        /* clear A accumulator */
    vxorpd  ymm3, ymm3, ymm3        /* clear B accumulator */

    xor     r11, r11                /* r11 = column index j */
    cmp     rax, 0
    je      .Lscalar_start

.Lvector:
    vmovupd ymm4, [r8 + r11*8]      /* load x[j..j+3] */
    vmovupd ymm5, [rsi + r11*8]     /* load A[i][j..j+3] */
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    vmovupd ymm5, [rdx + r11*8]     /* load B[i][j..j+3] */
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    cmp     r11, rax
    jl      .Lvector

.Lscalar_start:
    /* Reduce ymm2 (A sum) to scalar in xmm2 */
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2

    /* Reduce ymm3 (B sum) to scalar in xmm3 */
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

.Lscalar:
    cmp     r11, rdi
    jge     .Lscalar_end

    vmovsd  xmm4, [r8 + r11*8]      /* x[j] */
    vmovsd  xmm5, [rsi + r11*8]     /* A[i][j] */
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5

    vmovsd  xmm5, [rdx + r11*8]     /* B[i][j] */
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5

    inc     r11
    jmp     .Lscalar

.Lscalar_end:
    vmovsd  [rcx + r10*8], xmm2     /* tmp[i] = sumA */

    vmulsd  xmm4, xmm0, xmm2        /* alpha * sumA */
    vmulsd  xmm5, xmm1, xmm3        /* beta * sumB */
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + r10*8], xmm4      /* y[i] = alpha*sumA + beta*sumB */

    /* Advance to next row */
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]

    inc     r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv

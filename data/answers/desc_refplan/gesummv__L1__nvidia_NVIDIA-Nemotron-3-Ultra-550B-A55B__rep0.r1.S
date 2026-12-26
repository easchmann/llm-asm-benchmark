.code64
.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    /* rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
       xmm0 = alpha, xmm1 = beta */

    mov     %rdi, %rax
    and     $-4, %rax                 /* rax = n & -4, vector loop limit */

    xor     %r10, %r10                /* r10 = row index i */

.Louter:
    cmp     %rdi, %r10
    jge     .Lend

    vxorpd  %ymm2, %ymm2, %ymm2        /* clear A accumulator */
    vxorpd  %ymm3, %ymm3, %ymm3        /* clear B accumulator */

    xor     %r11, %r11                /* r11 = column index j */
    test    %rax, %rax
    je      .Lscalar_start

.Lvector:
    vmovupd (%r8, %r11, 8), %ymm4      /* load x[j..j+3] */
    vmovupd (%rsi, %r11, 8), %ymm5     /* load A[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx, %r11, 8), %ymm5     /* load B[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $4, %r11
    cmp     %rax, %r11
    jl      .Lvector

.Lscalar_start:
    /* Reduce ymm2 (A sum) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Reduce ymm3 (B sum) to scalar in xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar:
    cmp     %rdi, %r11
    jge     .Lscalar_end

    vmovsd  (%r8, %r11, 8), %xmm4      /* x[j] */
    vmovsd  (%rsi, %r11, 8), %xmm5     /* A[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx, %r11, 8), %xmm5     /* B[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    inc     %r11
    jmp     .Lscalar

.Lscalar_end:
    vmovsd  %xmm2, (%rcx, %r10, 8)     /* tmp[i] = sumA */

    vmulsd  %xmm0, %xmm2, %xmm4        /* alpha * sumA */
    vmulsd  %xmm1, %xmm3, %xmm5        /* beta * sumB */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9, %r10, 8)      /* y[i] = alpha*sumA + beta*sumB */

    /* Advance to next row */
    lea     (%rsi, %rdi, 8), %rsi
    lea     (%rdx, %rdi, 8), %rdx

    inc     %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv

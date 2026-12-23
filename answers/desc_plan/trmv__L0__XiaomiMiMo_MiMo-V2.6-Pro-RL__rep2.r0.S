    .text
    .globl trmv
    .type trmv, @function
trmv:
    /* System V: rdi = n, rsi = L, rdx = x, rcx = y */

    movq    %rdi, %r8                /* %r8 = rows remaining = n            */
    leaq    0(,%rdi,8), %r10         /* %r10 = row stride in bytes = 8*n     */
    /* %rsi = running row pointer (start of row i in L)                     */
    /* %rdx = constant base of x, %rcx = running output pointer (y+i)       */
    movq    $1, %r9                  /* %r9 = len = i+1                      */

    .p2align 4
.Lrow:
    movq    %rsi, %rax               /* %rax = pL  = &L[i*n]                 */
    movq    %rdx, %rdi               /* %rdi = px  = &x[0]                   */
    vxorpd  %ymm0, %ymm0, %ymm0      /* 4-lane accumulator, all zeros        */

    /* -------- vector loop: floor(len/4) chunks of 4 doubles -------------- */
    movq    %r9, %r11
    shrq    $2, %r11                 /* %r11 = number of full vector chunks  */
    testq   %r11, %r11
    je      .Lreduce
    .p2align 4
.Lvec:
    vmovupd (%rax), %ymm1            /* unaligned load L[i][j..j+3]          */
    vmovupd (%rdi), %ymm2            /* unaligned load x[j..j+3]             */
    vmulpd  %ymm2, %ymm1, %ymm1      /* no FMA: not in the allowed set       */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rdi
    decq    %r11
    jne     .Lvec
    /* %r11 == 0 here; j+3 <= i so every load stayed inside L and x          */

.Lreduce:
    /* %-ymm0 = [a0 a1 a2 a3] -> scalar a0+a1+a2+a3                          */
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = [a2 a3]                       */
    vaddpd  %xmm1, %xmm0, %xmm0      /* xmm0 = [a0+a2, a1+a3]                */
    vpermilpd $1, %xmm0, %xmm1       /* xmm1 = [a1+a3, a0+a2]                */
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0 = a0+a1+a2+a3                   */

    /* -------- scalar tail: len % 4 leftover elements --------------------- */
    movq    %r9, %r11
    andq    $3, %r11
    je      .Lstore
.Ltail:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdi
    decq    %r11
    jne     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx)            /* y[i]                                 */
    addq    $8, %rcx                 /* next output element                  */
    addq    %r10, %rsi               /* next row of L (8*n bytes further)    */
    incq    %r9                      /* len = i+1 -> i+2                     */
    decq    %r8
    jne     .Lrow

    vzeroupper
    ret
    .size trmv, .-trmv

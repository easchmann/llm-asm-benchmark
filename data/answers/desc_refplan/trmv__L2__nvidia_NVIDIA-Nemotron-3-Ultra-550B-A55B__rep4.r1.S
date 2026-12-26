.section .text
.globl trmv
.type trmv, @function
trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    testq   %rdi, %rdi
    jle     .Lreturn

    xorq    %r8, %r8              /* i = 0 */

.Louter_loop:
    leaq    1(%r8), %r10          /* r10 = i + 1 */
    movq    %r10, %r11
    andq    $-4, %r11             /* r11 = (i+1) & -4 */

    vxorpd  %ymm0, %ymm0, %ymm0   /* clear accumulator */

    xorq    %r9, %r9              /* j = 0 */
    cmpq    %r11, %r9
    jge     .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1           /* load L[i, j..j+3] */
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1    /* multiply by x[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate */
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

.Lscalar_loop:
    /* horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd      %xmm1, %xmm0, %xmm0 /* xmm0 = [a0+a2, a1+a3] */
    vhaddpd     %xmm0, %xmm0, %xmm0 /* xmm0[0] = sum of 4 elements */

    cmpq    %r10, %r9
    jge     .Lstore

.Lscalar_loop_body:
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop_body

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)   /* y[i] = sum */

    incq    %r8                   /* i++ */
    leaq    (%rsi,%rdi,8), %rsi   /* L += n * 8 (next row) */
    cmpq    %rdi, %r8
    jl      .Louter_loop

.Lreturn:
    vzeroupper
    ret
.size trmv, .-trmv

.text
.globl trmv
.type trmv, @function
trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    /* r8 = row index i */
    /* r9 = column index j */
    /* r10 = i + 1 */
    /* r11 = (i + 1) & -4 */
    /* ymm0 = vector accumulator (4 partial sums) */
    /* ymm1, ymm2 = temporaries */
    /* xmm0 = scalar accumulator after reduction */

    xorq    %r8, %r8                /* i = 0 */

.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone                  /* if i >= n, exit */

    leaq    1(%r8), %r10            /* r10 = i + 1 */
    movq    %r10, %r11
    andq    $-4, %r11               /* r11 = (i + 1) & -4 */

    vxorpd  %ymm0, %ymm0, %ymm0     /* clear vector accumulator */
    xorq    %r9, %r9                /* j = 0 */

    cmpq    $0, %r11
    je      .Lscalar_setup

.Lvector:
    vmovupd (%rsi,%r9,8), %ymm1     /* load L[i][j..j+3] */
    vmovupd (%rdx,%r9,8), %ymm2     /* load x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1     /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector

.Lscalar_setup:
    /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = sum of 4 lanes */

    /* scalar loop for remainder j = r11 .. i */
    cmpq    %r8, %r9
    jg      .Lstore                 /* if r11 > i, no scalar iterations */

.Lscalar:
    movsd   (%rsi,%r9,8), %xmm1     /* L[i][j] */
    mulsd   (%rdx,%r9,8), %xmm1     /* * x[j] */
    addsd   %xmm1, %xmm0            /* accumulate */
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lscalar

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)     /* y[i] = sum */

    /* advance to next row: L += n * 8 */
    leaq    (%rsi,%rdi,8), %rsi
    incq    %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    ret
.size trmv, .-trmv

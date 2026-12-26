.section .text
.globl trmv
.type trmv, @function
trmv:
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = L (const double *)
     * rdx = x (const double *)
     * rcx = y (double *)
     */
    testq   %rdi, %rdi          /* n <= 0 guard (spec says n>=1) */
    jle     .Ldone

    xorq    %r8, %r8            /* i = 0 (row index) */

.Louter_loop:
    cmpq    %rdi, %r8           /* if i >= n, done */
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0 /* clear 4-lane accumulator */

    /* r11 = (i+1) rounded down to multiple of 4 */
    movq    %r8, %r10
    incq    %r10                /* r10 = i + 1 */
    movq    %r10, %r11
    andq    $-4, %r11           /* r11 = (i+1) & -4 */

    xorq    %r9, %r9            /* j = 0 (column index) */
    testq   %r11, %r11
    jz      .Lscalar_loop       /* no full vectors in this row */

.Lvector_loop:
    vmovupd (%rsi, %r9, 8), %ymm1       /* load 4 doubles from L row */
    vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1 /* multiply by 4 doubles from x */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

.Lscalar_loop:
    /* Horizontal reduction of ymm0 (4 doubles) -> xmm0 (low qword) */
    vextractf128 $1, %ymm0, %xmm1       /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0         /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0         /* hadd within low 128 -> sum in both lanes */

    /* Remaining scalar columns j = r9 .. i */
    movq    %r8, %r10           /* r10 = i */
    cmpq    %r10, %r9
    jg      .Lstore             /* none left */

.Lscalar_body:
    vmovsd  (%rsi, %r9, 8), %xmm1       /* L[i][j] */
    vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1 /* * x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate */
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_body

.Lstore:
    vmovsd  %xmm0, (%rcx, %r8, 8)       /* y[i] = sum */

    /* Advance to next row: L += n * sizeof(double) */
    leaq    (%rsi, %rdi, 8), %rsi
    incq    %r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv

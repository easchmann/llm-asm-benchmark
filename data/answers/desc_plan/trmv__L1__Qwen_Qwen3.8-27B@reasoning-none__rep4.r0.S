/* x86-64 Linux, System V ABI */
/* void trmv(long n, const double *L, const double *x, double *y); */

.text
.globl trmv
.type trmv, @function

trmv:
    /* Arguments: rdi=n, rsi=L, rdx=x, rcx=y */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8

    movq    %rdi, %r14      /* r14 = n */
    movq    %rsi, %r12      /* r12 = L base */
    movq    %rdx, %r13      /* r13 = x base */
    movq    %rcx, %r15      /* r15 = y base */

    xorl    %r8d, %r8d      /* r8 = i, row index */

.outer:
    cmpq    %r14, %r8
    jge     .done

    /* rax = i * n */
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r12, %rax      /* rax = &L[i][0] */
    movq    %rax, %r9       /* r9 = &L[i][0] */

    /* Accumulator for dot product */
    vpxor   %ymm3, %ymm3    /* ymm3 = 0 */

    /* Tail scalar accumulator */
    vpxor   %xmm4, %xmm4    /* xmm4 = 0.0 */

    xorl    %esi, %esi      /* esi = j */

    /* SIMD inner loop: while j + 3 <= i */
    movq    %r8, %r11
    subq    $3, %r11        /* r11 = i - 3 */

    .simd_check:
    cmpq    $0, %r11
    jle     .tail           /* if i-3 <= 0, no SIMD iterations... wait, if i=3, i-3=0, j=0<=0 so one iteration. Fix: j <= i-3, so if i-3 >= 0, we can have iterations starting from j=0 */
    
    /* Actually, let me just check: while j <= i-3 */
    cmpq    %r11, %rsi
    jg      .tail

    /* Load 4 doubles from L[i][j..j+3] */
    leaq    (%r9, %rsi, 8), %r10
    vmovupd %r10, %ymm0

    /* Load 4 doubles from x[j..j+3] */
    leaq    (%r13, %rsi, 8), %r11
    vmovupd %r11, %ymm1

    vfmulpd %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    addq    $4, %rsi
    jmp     .simd_check

    .tail:
    /* Scalar tail: j from current esi to r8 (i) */
    cmpq    %r8, %rsi
    jg      .horizontal

    .scalar_loop:
    cmpq    %r8, %rsi
    jg      .horizontal

    leaq    (%r9, %rsi, 8), %r10
    movsd   (%r10), %xmm0
    leaq    (%r13, %rsi, 8), %r11
    movsd   (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    addq    $1, %rsi
    jmp     .scalar_loop

    .horizontal:
    /* Horizontal sum of ymm3 -> scalar */
    vextractf128 %xmm0, %ymm3, 0   /* [a, b] */
    vextractf128 %xmm1, %ymm3, 1   /* [c, d] */
    vaddpd   %xmm1, %xmm0, %xmm2   /* [a+c, b+d] */

    /* Extract two doubles and add */
    vextractpd %r10d, %xmm2, 1
    vextractpd %r11d, %xmm2, 0
    movq     %r10d, %xmm0
    movq     %r11d, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm5   /* xmm5 = a+b+c+d */

    /* Add tail scalar */
    vaddsd   %xmm4, %xmm5, %xmm5

    /* Store to y[i] */
    leaq    (%r15, %r8, 8), %r11
    movsd   %xmm5, (%r11)

    /* Next row */
    addq    $1, %r8
    jmp     .outer

    .done:
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv

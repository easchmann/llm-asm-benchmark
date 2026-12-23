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
    vxorpd  %ymm3, %ymm3, %ymm3   /* ymm3 = 0 */

    /* Tail scalar accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4   /* xmm4 = 0 */

    xorl    %esi, %esi      /* esi = j */

    /* SIMD inner loop: while j <= i-3 (i.e., j+3 <= i) */
    movq    %r8, %r11
    subq    $3, %r11        /* r11 = i - 3 */

    .simd_check:
    cmpq    %r11, %rsi
    jg      .tail           /* if j > i-3, go to tail */

    /* Load 4 doubles from L[i][j..j+3] */
    leaq    (%r9, %rsi, 8), %r10
    vmovupd (%r10), %ymm0

    /* Load 4 doubles from x[j..j+3] */
    leaq    (%r13, %rsi, 8), %r11
    vmovupd (%r11), %ymm1

    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    addq    $4, %rsi
    jmp     .simd_check

    .tail:
    /* Scalar tail: j from current esi to r8 (i) inclusive */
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
    /* Horizontal sum of ymm3 -> scalar in xmm0 */
    /* Extract lower and upper 128 bits of ymm3 */
    vextractf128 $0, %ymm3, %xmm0   /* xmm0 = [a, b] */
    vextractf128 $1, %ymm3, %xmm1   /* xmm1 = [c, d] */
    vaddpd   %xmm1, %xmm0, %xmm0    /* xmm0 = [a+c, b+d] */

    /* Combine the two elements in xmm0: (a+c) + (b+d) */
    /* Extract both doubles and add */
    vextractpd $0, %xmm0, %eax
    vextractpd $1, %xmm0, %ecx
    movq      %rax, %xmm2
    movq      %rcx, %xmm3
    vaddsd    %xmm3, %xmm2, %xmm2   /* xmm2 = (a+c)+(b+d) */

    /* Add tail scalar */
    vaddsd    %xmm4, %xmm2, %xmm2

    /* Store to y[i] */
    leaq    (%r15, %r8, 8), %r11
    movsd   %xmm2, (%r11)

    /* Next row */
    addq    $1, %r8
    jmp     .outer

    .done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv

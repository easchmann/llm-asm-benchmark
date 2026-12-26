/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * x86-64 Linux, System V ABI, AT&T syntax.
 * Computes y = L * x where L is a lower triangular matrix stored row-major.
 * Only the lower triangle (including diagonal) of L is used.
 */

    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10

    movq    %rdi, %r13      /* r13 = n */
    movq    %rsi, %rbx      /* rbx = L base */
    movq    %rdx, %r12      /* r12 = x base */
    movq    %rcx, %r14      /* r14 = y base */
    imulq   $8, %r13, %r15  /* r15 = n * 8 (row stride in bytes) */

    movq    $0, %rax        /* rax = i (outer loop index) */

.Louter:
    cmpq    %r13, %rax
    jge     .Lend

    /* i = rax, m = i + 1 (number of elements in inner dot product) */
    leaq    1(%rax), %rcx   /* rcx = m = i + 1 */

    /* Vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Pointers for inner loop */
    movq    %r12, %rdx      /* rdx -> x[0] */

    /* Compute L row start: rbx + i * (n*8) */
    imulq   %r15, %rax, %r10   /* r10 = i * n * 8 */
    leaq    (%rbx, %r10), %r10 /* r10 = L + i * n */

    /* Inner loop: j from 0 to i, m elements total */
    /* Vector part: while m >= 4 */
    cmpl    $4, %ecx
    jl      .Lscalar

.Lvec:
    vmovupd 0(%rdx), %ymm1    /* x[j..j+3] */
    vmovupd 0(%r10), %ymm2    /* L[j..j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* ymm0 += ymm1 * ymm2 */
    addq      $32, %rdx
    addq      $32, %r10
    subl      $4, %ecx
    cmpl      $4, %ecx
    jge       .Lvec

.Lscalar:
    /* Scalar remainder: ecx = 0..3 elements left */
    cmpl      $0, %ecx
    je        .Lhsum
.Lscl:
    movq      (%rdx), %xmm1     /* x[j] */
    movq      (%r10), %xmm2     /* L[j] */
    vmulpd    %xmm1, %xmm2, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    addq      $8, %rdx
    addq      $8, %r10
    decl      %ecx
    cmpl      $0, %ecx
    jg        .Lscl

.Lhsum:
    /* Horizontal sum of ymm0: (x0+x1)+(x2+x3) */
    vextractf128  $1, %ymm0, %xmm1    /* xmm1 = [x2, x3] */
    vaddpd        %xmm1, %xmm0, %xmm0 /* xmm0 = [x0+x2, x1+x3] */
    movlhps       %xmm0, %xmm1        /* xmm1 = [x0+x2, x0+x2] */
    vaddpd        %xmm1, %xmm0, %xmm0 /* xmm0 = [2*(x0+x2), (x0+x2)+(x1+x3)] */
    movhlps       %xmm0, %xmm1        /* xmm1 = [(x0+x2)+(x1+x3), (x0+x2)+(x1+x3)] */
    /* xmm1 lower double = the total sum */
    movsd         %xmm1, 0(%r14, %rax, 8)

    /* Next outer iteration */
    addq          $1, %rax
    jmp           .Louter

.Lend:
    popq          %r10
    popq          %r15
    popq          %r14
    popq          %r13
    popq          %r12
    popq          %rbx
    popq          %rbp
    ret

    .size trmv, .-trmv

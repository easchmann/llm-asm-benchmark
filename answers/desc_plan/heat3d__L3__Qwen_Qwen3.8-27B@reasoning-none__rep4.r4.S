/*
 * heat3d: 3D heat equation update
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.Lc0125:
    .quad 0x3fc0000000000000   /* 0.125 */
.Lc0250:
    .quad 0x3fd0000000000000   /* 0.25  */

    .text
heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r8
    pushq   %rbx

    /*
     * Register plan:
     *   r12 = n
     *   r13 = i (loop variable)
     *   r14 = j (loop variable)
     *   r15 = n*n*8 (i-stride in bytes)
     *   rbp = outer loop counter (tsteps * 2, decrementing)
     *   rbx = src base pointer
     *   r8  = dst base pointer
     *   r9  = current src pointer (for k-dimension)
     *   r11 = n-2 (used for comparisons)
     *   r10 = remaining k elements in innermost loop
     *   rax = temp for j-stride (n*8)
     *   xmm14 = broadcast 0.125
     *   xmm15 = broadcast 0.25
     */

    /* Save n */
    movq    %rsi, %r12

    /* Compute n*n*8 and store in r15 */
    movq    %r12, %rax
    imulq   %rax, %rax            /* rax = n*n */
    salq    $3, %rax            /* rax = n*n*8 */
    movq    %rax, %r15

    /* Load and broadcast 0.125 to xmm14 */
    movsd   .Lc0125(%rip), %xmm0
    movsd   .Lc0125(%rip), %xmm1
    unpcklpd %xmm0, %xmm1      /* xmm1 = [0.125, 0.125] */
    movdqa  %xmm1, %xmm14

    /* Load and broadcast 0.25 to xmm15 */
    movsd   .Lc0250(%rip), %xmm0
    movsd   .Lc0250(%rip), %xmm1
    unpcklpd %xmm0, %xmm1      /* xmm1 = [0.25, 0.25] */
    movdqa  %xmm1, %xmm15

    /* r11 = n - 2 */
    movq    %r12, %r11
    subq    $2, %r11

    /* Outer loop counter: rbp = tsteps * 2 */
    movq    %rdi, %rbp
    addq    %rdi, %rbp

    testq   %rbp, %rbp
    jle     .Ldone

    /* Initialize src and dst for first pass */
    movq    %rdx, %rbx          /* src = A */
    movq    %rcx, %r8           /* dst = B */

.Lpass_loop:
    /* i loop: i from 1 to n-2 */
    movl    $1, %r13d

.Li_loop:
    cmpq    %r11, %r13
    jg      .Li_done

    /* j loop: j from 1 to n-2 */
    movl    $1, %r14d

.Lj_loop:
    cmpq    %r11, %r14
    jg      .Lj_done

    /* Compute byte offset for (i, j, 1) in src */
    /* r9 = rbx + (i*n*n + j*n + 1) * 8 */
    movq    %r12, %rax
    imulq   %rax, %rax            /* rax = n*n */
    imulq   %r13, %rax          /* rax = i * n*n */
    movq    %r12, %rcx
    imulq   %r14, %rcx          /* rcx = j * n */
    addq    %rcx, %rax          /* rax = i*n*n + j*n */
    leaq    1(%rax), %rax       /* rax = i*n*n + j*n + 1 */
    salq    $3, %rax            /* rax = (i*n*n + j*n + 1) * 8 */
    leaq    (%rbx, %rax), %r9   /* r9 = src + offset */

    /* r10 = n-2 = remaining k elements */
    movq    %r11, %r10

.Lk_vec:
    cmpq    $4, %r10
    jl      .Lk_scalar

    /* Vector load 4 doubles from k-1, k, k+1 */
    movapd  -8(%r9), %xmm0      /* k-1 neighbors */
    movapd  (%r9), %xmm1        /* center */
    movapd  8(%r9), %xmm2       /* k+1 neighbors */

    /* j-stride: n*8, stored in rax */
    movq    %r12, %rax
    salq    $3, %rax            /* rax = n*8 */

    /* j-1 neighbors: r9 - n*8 */
    movq    %r9, %rcx
    subq    %rax, %rcx
    movapd  (%rcx), %xmm3

    /* j+1 neighbors: r9 + n*8 */
    movq    %r9, %rcx
    addq    %rax, %rcx
    movapd  (%rcx), %xmm4

    /* i-stride: r15 = n*n*8 */
    /* i-1 neighbors: r9 - n*n*8 */
    movq    %r9, %rcx
    subq    %r15, %rcx
    movapd  (%rcx), %xmm5

    /* i+1 neighbors: r9 + n*n*8 */
    movq    %r9, %rcx
    addq    %r15, %rcx
    movapd  (%rcx), %xmm6

    /* Sum all 6 neighbors */
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm0
    addpd   %xmm6, %xmm0

    /* result = center*0.25 + sum*0.125 */
    mulpd   %xmm15, %xmm1       /* center * 0.25 */
    mulpd   %xmm14, %xmm0       /* sum * 0.125 */
    addpd   %xmm1, %xmm0        /* result */

    /* Store to dst: offset = r9 - rbx */
    movq    %r9, %rax
    subq    %rbx, %rax
    movapd  %xmm0, (%r8, %rax, 1)

    /* Advance k by 4 elements (32 bytes) */
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    testq   %r10, %r10
    jle     .Lj_next

.Lk_scalar_loop:
    /* Scalar: load 6 neighbors + center at r9 */
    movsd   -8(%r9), %xmm0
    movsd   (%r9), %xmm1
    movsd   8(%r9), %xmm2

    /* j-stride: n*8, stored in rax */
    movq    %r12, %rax
    salq    $3, %rax

    /* j-1 */
    movq    %r9, %rcx
    subq    %rax, %rcx
    movsd   (%rcx), %xmm3

    /* j+1 */
    movq    %r9, %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm4

    /* i-stride: r15 */
    /* i-1 */
    movq    %r9, %rcx
    subq    %r15, %rcx
    movsd   (%rcx), %xmm5

    /* i+1 */
    movq    %r9, %rcx
    addq    %r15, %rcx
    movsd   (%rcx), %xmm6

    /* Sum neighbors */
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0

    /* result = center*0.25 + sum*0.125 */
    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0

    /* Store */
    movq    %r9, %rax
    subq    %rbx, %rax
    movsd   %xmm0, (%r8, %rax, 1)

    /* Advance */
    addq    $8, %r9
    decq    %r10
    jne     .Lk_scalar_loop

.Lj_next:
    /* j++ */
    leaq    1(%r14), %r14
    cmpq    %r11, %r14
    jle     .Lj_loop

.Lj_done:
    /* i++ */
    leaq    1(%r13), %r13
    cmpq    %r11, %r13
    jle     .Li_loop

.Li_done:
    /* Swap src and dst for next pass */
    movq    %r8, %r10
    movq    %rbx, %r8
    movq    %r10, %rbx

    /* Decrement outer counter */
    decq    %rbp
    testq   %rbp, %rbp
    jg      .Lpass_loop

.Ldone:
    popq    %rbx
    popq    %r8
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size heat3d, .-heat3d

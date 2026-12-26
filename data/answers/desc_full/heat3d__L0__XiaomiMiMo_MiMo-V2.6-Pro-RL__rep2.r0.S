    .text
    .p2align 5
    .globl heat3d
    .type heat3d, @function
/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A,B : n x n x n, (i,j,k) -> ((i*n + j)*n + k), k runs fastest.
 * Each time step does two sweeps:  A -> B, then B -> A.
 * We simply run 2*tsteps "phases", swapping the roles of A and B each time.
 *
 * Register allocation (kept for the whole function):
 *   rdi  = number of phases left (2*tsteps)
 *   rsi  = n
 *   rdx  = base of the *source* array of the current phase
 *   rcx  = dst_base - src_base            (negated at each phase change)
 *   r8   = +8*n*n   (element offset of one plane, i step)
 *   r10  = -8*n*n
 *   r9   = +8*n     (element offset of one row, j step)
 *   r11  = -8*n
 *   rbx  = (n-2) / 4   number of full 4-wide k chunks in a row
 *   rbp  = (n-2) % 4   length of the scalar tail of a row
 *   r12  = i counter
 *   r15  = j counter
 *   r13  = &src(i,j,1)          (walking row pointer)
 *   r14  = chunk pointer        (walking k pointer)
 *   rax  = inner loop counter
 *
 *  ymm14 = 2.0 , ymm15 = 0.125
 */
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (%rdi,%rdi), %rdi          /* rdi = 2 * tsteps          */
    movq    %rsi, %r9
    shlq    $3, %r9                    /* r9  = 8*n                 */
    movq    %rsi, %r8
    imulq   %r9, %r8                   /* r8  = 8*n*n               */
    movq    %r9, %r11
    negq    %r11                       /* r11 = -8*n                */
    movq    %r8, %r10
    negq    %r10                       /* r10 = -8*n*n              */

    leaq    -2(%rsi), %rbx             /* n-2                       */
    movq    %rbx, %rbp
    andq    $3, %rbp                   /* rem = (n-2) & 3           */
    shrq    $2, %rbx                   /* vec = (n-2) >> 2          */

    vmovupd .LC2(%rip), %ymm14         /* 2.0                       */
    vmovupd .LC18(%rip), %ymm15        /* 0.125                     */

    subq    %rdx, %rcx                 /* rcx = B - A               */

    .p2align 4
.Lphase:
    /* row pointer = src + 8*n*n + 8*n + 8  ->  &src(1,1,1) */
    movq    %rdx, %r13
    addq    %r8, %r13
    addq    %r9, %r13
    addq    $8, %r13

    leaq    -2(%rsi), %r12             /* i = 1 .. n-2              */
.Liloop:
    leaq    -2(%rsi), %r15             /* j = 1 .. n-2              */
.Ljloop:
    movq    %r13, %r14                 /* k pointer = &src(i,j,1)   */

    /* ---------- vector part: 4 doubles per iteration ---------- */
    movq    %rbx, %rax
    testq   %rax, %rax
    jz      .Lstail
    .p2align 4
.Lvloop:
    vmovupd (%r14), %ymm0              /* c = A[i,j,k..k+3]         */
    vmovupd (%r14,%r8), %ymm1          /* A[i+1,j,k..]              */
    vmovupd (%r14,%r10), %ymm2         /* A[i-1,j,k..]              */
    vmovupd (%r14,%r9), %ymm3          /* A[i,j+1,k..]              */
    vmovupd (%r14,%r11), %ymm4         /* A[i,j-1,k..]              */
    vmovupd 8(%r14), %ymm5             /* A[i,j,k+1..k+4]           */
    vmovupd -8(%r14), %ymm6            /* A[i,j,k-1..k+2]           */

    vmulpd  %ymm0, %ymm14, %ymm7       /* t = 2.0*c                 */
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1        /* s_i                       */
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3        /* s_j                       */
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5        /* s_k                       */

    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1        /* t1 + t2                   */
    vaddpd  %ymm5, %ymm1, %ymm1        /* (t1+t2) + t3              */
    vaddpd  %ymm1, %ymm0, %ymm0        /* c + (...)                 */
    vmovupd %ymm0, (%r14,%rcx)         /* dst[i,j,k..k+3]           */
    addq    $32, %r14
    decq    %rax
    jnz     .Lvloop

    /* ---------- scalar tail (1..3 elements) ---------- */
.Lstail:
    movq    %rbp, %rax
    testq   %rax, %rax
    jz      .Lnextrow
.Lsloop:
    vmovsd  (%r14), %xmm0
    vmovsd  (%r14,%r8), %xmm1
    vmovsd  (%r14,%r10), %xmm2
    vmovsd  (%r14,%r9), %xmm3
    vmovsd  (%r14,%r11), %xmm4
    vmovsd  8(%r14), %xmm5
    vmovsd  -8(%r14), %xmm6

    vmulsd  %xmm0, %xmm14, %xmm7
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5

    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rcx)
    addq    $8, %r14
    decq    %rax
    jnz     .Lsloop

.Lnextrow:
    addq    %r9, %r13                  /* next j row: &src(i,j+1,1) */
    decq    %r15
    jnz     .Ljloop
    /* after the j loop r13 = &src(i,n-1,1); +2 rows -> &src(i+1,1,1) */
    leaq    (%r13,%r9,2), %r13
    decq    %r12
    jnz     .Liloop

    /* swap source/destination for the next phase */
    addq    %rcx, %rdx                 /* src base := old dst base  */
    negq    %rcx                       /* delta := -delta           */
    decq    %rdi
    jnz     .Lphase

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .p2align 5
.LC2:
    .double 2.0, 2.0, 2.0, 2.0
.LC18:
    .double 0.125, 0.125, 0.125, 0.125

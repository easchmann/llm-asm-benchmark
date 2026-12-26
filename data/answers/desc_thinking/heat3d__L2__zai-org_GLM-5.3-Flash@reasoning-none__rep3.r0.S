/*
 * heat3d(long tsteps, long n, double *A, double *B)   (System V x86-64)
 *
 * Runs tsteps steps of the explicit 3-D 7-point heat stencil over the
 * interior 1 <= i,j,k <= n-2 of two n x n x n fields (last index fastest).
 *
 *   dst[i][j][k] = 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *                + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *                + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 *                + src[i][j][k];
 *
 * First with (src,dst) = (A,B), then with (B,A).  Boundary elements of
 * both arrays are never written.
 *
 * Vectorisation: along the contiguous k axis, 4 doubles (AVX 256-bit) per
 * iteration.  All taps (k+-1, j+-1, i+-1 and centre) are plain base+index
 * unaligned loads, so no cross-lane shifts or gathers are needed:
 *   address of tap (i+di, j+dj, k+dk) = rowptr + 8*(di*n*n + dj*n + dk).
 * A fractional tail (rem = (n-2) & 3 lanes) is computed through the same
 * vector path but only its valid lanes are stored, so boundary elements
 * are never touched.  No AVX-512, no calls, everything computed at run
 * time from n.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Seed (r12,r13) = (B,A); the xchg below swaps them before every half
       step, so the passes alternate A->B, B->A, A->B, ...               */
    movq    %rdx, %r13              /* r13 = A    */
    movq    %rcx, %r12              /* r12 = B    */
    movq    %rdi, %r10
    addq    %r10, %r10              /* r10 = 2*tsteps, one half step each */

    /* Loop-invariant constants derived from n. */
    movq    %rsi, %r14              /* r14 = n   (scale for j+1 tap)  */
    movq    %r14, %r15
    imulq   %r14, %r15              /* r15 = n*n (scale for i+1 tap)  */
    movq    %r15, %r9
    negq    %r9                     /* r9  = -n*n (scale for i-1 tap) */
    movq    %r14, %rsi
    negq    %rsi                    /* rsi = -n   (scale for j-1 tap) */
    leaq    -2(%r14), %rax          /* m = n-2 interior points/axis   */
    movq    %rax, %r11
    shrq    $2, %r11                /* r11 = full 4-lane chunks/row   */
    andl    $3, %eax                /* rem = m & 3                    */
    movq    %rax, %rdi

    vbroadcastsd .Lc125(%rip), %ymm0 /* ymm0 = 0.125 */

.Lpass_loop:
    xchgq   %r12, %r13              /* r12 = src base, r13 = dst base */
    leaq    (%r12,%r15,8), %rbx
    leaq    (%rbx,%r14,8), %rbx     /* rbx = &src[(n+1)*n] row (1,1),k=0 */
    movq    %r13, %rcx
    subq    %r12, %rcx              /* rcx = dst - src (byte delta)   */
    leaq    -2(%r14), %rdx          /* number of i slabs              */
.Li_loop:
    leaq    -2(%r14), %r8           /* number of j rows in this slab  */
.Lj_loop:
    leaq    8(%rbx), %rbp           /* rbp -> src row base + k = 1    */
    movq    %r11, %rax
    testq   %rax, %rax
    je      .Ltail
.Lchunk_loop:
    vmovupd (%rbp), %ymm10          /* centre                         */
    vmovupd (%rbp,%r15,8), %ymm4    /* src[i+1][j][k0..k0+3]          */
    vmovupd (%rbp,%r9,8),  %ymm5    /* src[i-1][j][k0..k0+3]          */
    vmovupd (%rbp,%r14,8), %ymm6    /* src[i][j+1][k0..k0+3]          */
    vmovupd (%rbp,%rsi,8), %ymm7    /* src[i][j-1][k0..k0+3]          */
    vmovupd 8(%rbp), %ymm8          /* k+1                            */
    vmovupd -8(%rbp), %ymm9         /* k-1                            */
    vaddpd  %ymm10, %ymm10, %ymm11  /* 2*centre                       */
    vsubpd  %ymm11, %ymm4,  %ymm4   /* A[i+1] - 2*c                   */
    vaddpd  %ymm5,  %ymm4,  %ymm4   /* + A[i-1]   = laplacian in i    */
    vsubpd  %ymm11, %ymm6,  %ymm6
    vaddpd  %ymm7,  %ymm6,  %ymm6   /* laplacian in j                 */
    vsubpd  %ymm11, %ymm8,  %ymm8
    vaddpd  %ymm9,  %ymm8,  %ymm8   /* laplacian in k                 */
    vmulpd  %ymm0,  %ymm4,  %ymm4   /* 0.125 * di                     */
    vmulpd  %ymm0,  %ymm6,  %ymm6   /* 0.125 * dj                     */
    vmulpd  %ymm0,  %ymm8,  %ymm8   /* 0.125 * dk                     */
    vaddpd  %ymm6,  %ymm4,  %ymm4   /* 0.125*di + 0.125*dj            */
    vaddpd  %ymm8,  %ymm4,  %ymm4   /* + 0.125*dk                     */
    vaddpd  %ymm10, %ymm4,  %ymm4   /* + centre                       */
    vmovupd %ymm4, (%rbp,%rcx)      /* store to dst                   */
    addq    $32, %rbp               /* next 4 k lanes                 */
    decq    %rax
    jnz     .Lchunk_loop
.Ltail:
    testq   %rdi, %rdi
    je      .Lrow_end
    /* Same stencil for the trailing < 4 lanes; only the first 'rem'
       lanes are valid interior k values and only they are stored.      */
    vmovupd (%rbp), %ymm10
    vmovupd (%rbp,%r15,8), %ymm4
    vmovupd (%rbp,%r9,8),  %ymm5
    vmovupd (%rbp,%r14,8), %ymm6
    vmovupd (%rbp,%rsi,8), %ymm7
    vmovupd 8(%rbp), %ymm8
    vmovupd -8(%rbp), %ymm9
    vaddpd  %ymm10, %ymm10, %ymm11
    vsubpd  %ymm11, %ymm4,  %ymm4
    vaddpd  %ymm5,  %ymm4,  %ymm4
    vsubpd  %ymm11, %ymm6,  %ymm6
    vaddpd  %ymm7,  %ymm6,  %ymm6
    vsubpd  %ymm11, %ymm8,  %ymm8
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vmulpd  %ymm0,  %ymm4,  %ymm4
    vmulpd  %ymm0,  %ymm6,  %ymm6
    vmulpd  %ymm0,  %ymm8,  %ymm8
    vaddpd  %ymm6,  %ymm4,  %ymm4
    vaddpd  %ymm8,  %ymm4,  %ymm4
    vaddpd  %ymm10, %ymm4,  %ymm4
    vmovsd  %xmm4, (%rbp,%rcx)      /* lane 0 (k = 1 + 4*full)        */
    cmpq    $2, %rdi
    jb      .Lrow_end
    vpermilpd $1, %xmm4, %xmm5
    vmovsd  %xmm5, 8(%rbp,%rcx)     /* lane 1                         */
    cmpq    $3, %rdi
    jb      .Lrow_end
    vextractf128 $1, %ymm4, %xmm5
    vmovsd  %xmm5, 16(%rbp,%rcx)    /* lane 2                         */
.Lrow_end:
    leaq    (%rbx,%r14,8), %rbx     /* next row of the slab: +n elems */
    decq    %r8
    jnz     .Lj_loop
    leaq    (%rbx,%r14,8), %rbx     /* row (i,n-2) -> row (i+1,1) is  */
    leaq    (%rbx,%r14,8), %rbx     /* +3n elements total (+2n more)  */
    decq    %rdx
    jnz     .Li_loop
    decq    %r10
    jnz     .Lpass_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 4
.Lc125:
    .quad 0x3fc0000000000000        /* 0.125 */

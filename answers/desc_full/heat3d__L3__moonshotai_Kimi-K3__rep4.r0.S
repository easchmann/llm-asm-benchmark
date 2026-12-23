    .text
    .globl  heat3d
    .type   heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B

   One sweep computes, for 1 <= i,j,k <= n-2, with c = src(i,j,k):
     dst(i,j,k) = c + 0.125*( (src(i-1,j,k) - 2c + src(i+1,j,k))
                            + (src(i,j-1,k) - 2c + src(i,j+1,k))
                            + (src(i,j,k-1) - 2c + src(i,j,k+1)) )
   Each time step is two sweeps (A->B then B->A), so we run 2*tsteps
   sweeps, swapping source and destination after each sweep.
   Boundary elements are never written.

   Register use:
     r8  = source base           r9  = destination base
     r10 = &src[i][0][0]         r11 = &src[i][j][1]
     rsi = i counter             rdi = j counter
     rcx = k counter             rdx = running src pointer
     rbp = running dst pointer   rbx = sweeps remaining
     r13 = row bytes (8n)        r12 = -row bytes
     r14 = plane bytes (8n*n)    rax = -plane bytes
     r15 = n-2 (interior size)   ymm4 = packed 0.125            */

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    -2(%rsi), %r15          /* m = n - 2 */
    leaq    (,%rsi,8), %r13         /* row stride in bytes */
    movq    %r13, %r14
    imulq   %rsi, %r14              /* plane stride in bytes */
    movq    %r13, %r12
    negq    %r12                    /* -row stride */
    movq    %r14, %rax
    negq    %rax                    /* -plane stride */

    leaq    (%rdi,%rdi), %rbx       /* 2*tsteps sweeps remain */
    movq    %rdx, %r8               /* src = A */
    movq    %rcx, %r9               /* dst = B */

    vbroadcastsd .Lc0p125(%rip), %ymm4

.Lsweep:
    leaq    (%r8,%r14), %r10        /* i = 1 */
    movq    %r15, %rsi
.Li:
    leaq    8(%r10,%r13), %r11      /* j = 1, k = 1 */
    movq    %r15, %rdi
.Lj:
    movq    %r11, %rdx
    movq    %r11, %rbp
    subq    %r8, %rbp
    addq    %r9, %rbp               /* dst pointer matching rdx */

    movq    %r15, %rcx
    shrq    $2, %rcx                /* full 4-wide vectors */
    jz      .Lk_tail

    .p2align 4
.Lk_vec:
    vmovupd (%rdx), %ymm0           /* c */
    vaddpd  %ymm0, %ymm0, %ymm6     /* 2c */

    vmovupd (%rdx,%rax), %ymm1      /* src[i-1][j][k] */
    vsubpd  %ymm6, %ymm1, %ymm1
    vaddpd  (%rdx,%r14), %ymm1, %ymm1   /* + src[i+1][j][k] */

    vmovupd (%rdx,%r12), %ymm2      /* src[i][j-1][k] */
    vsubpd  %ymm6, %ymm2, %ymm2
    vaddpd  (%rdx,%r13), %ymm2, %ymm2   /* + src[i][j+1][k] */

    vmovupd -8(%rdx), %ymm3         /* src[i][j][k-1] */
    vsubpd  %ymm6, %ymm3, %ymm3
    vaddpd  8(%rdx), %ymm3, %ymm3       /* + src[i][j][k+1] */

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)

    addq    $32, %rdx
    addq    $32, %rbp
    decq    %rcx
    jnz     .Lk_vec

.Lk_tail:
    movq    %r15, %rcx
    andq    $3, %rcx                /* remaining k = m mod 4 */
    jz      .Lrow_done
.Lk_scalar:
    vmovsd  (%rdx), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm6

    vmovsd  (%rdx,%rax), %xmm1
    vsubsd  %xmm6, %xmm1, %xmm1
    vaddsd  (%rdx,%r14), %xmm1, %xmm1

    vmovsd  (%rdx,%r12), %xmm2
    vsubsd  %xmm6, %xmm2, %xmm2
    vaddsd  (%rdx,%r13), %xmm2, %xmm2

    vmovsd  -8(%rdx), %xmm3
    vsubsd  %xmm6, %xmm3, %xmm3
    vaddsd  8(%rdx), %xmm3, %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp)

    addq    $8, %rdx
    addq    $8, %rbp
    decq    %rcx
    jnz     .Lk_scalar

.Lrow_done:
    addq    %r13, %r11              /* j++ */
    decq    %rdi
    jnz     .Lj

    addq    %r14, %r10              /* i++ */
    decq    %rsi
    jnz     .Li

    xchgq   %r8, %r9                /* swap source and destination */
    decq    %rbx
    jnz     .Lsweep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.Lc0p125:
    .quad   0x3FC0000000000000      /* 0.125 */

    .section .note.GNU-stack,"",@progbits

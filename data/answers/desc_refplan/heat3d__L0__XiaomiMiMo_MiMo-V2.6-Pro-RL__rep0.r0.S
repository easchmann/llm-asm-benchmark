/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  System V AMD64 ABI : rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  A and B are n x n x n arrays, element (i,j,k) at ((i*n)+j)*n + k.
 *  Two half-steps (A -> B, B -> A) are performed per time step, so the
 *  number of half-steps is 2 * tsteps.  After an even number of
 *  half-steps the last half-step wrote A, as in the reference code.
 *
 *  Register usage
 *    rdi  : remaining half-steps (2*tsteps, counted down)
 *    rsi  : n (untouched)
 *    rdx  : base pointer of the source array for the current half step
 *    rcx  : base pointer of the destination array (swapped with rdx)
 *    r15  : 8*n  (byte stride of the j / neighbour lines)
 *    r8   : i     r9 : j     r10 : k (or scratch outside the k loops)
 *    r11  : bound for the current k loop
 *    rax  : source line (i,j,0)      r14 : destination line (i,j,0)
 *    rbx  : source line (i-1,j,0)    rbp : source line (i+1,j,0)
 *    r12  : source line (i,j-1,0)    r13 : source line (i,j+1,0)
 *    ymm15: 0.125 broadcast to all four lanes (xmm15 low lane = 0.125)
 *
 *  Arithmetic, identical in the vector and in the scalar part and in the
 *  same order as the C expression:
 *
 *      di = ((src[i+1,j,k] - (c+c)) + src[i-1,j,k])
 *      dj = ((src[i,j+1,k] - (c+c)) + src[i,j-1,k])
 *      dk = ((src[i,j,k+1] - (c+c)) + src[i,j,k-1])
 *      dst[i,j,k] = (((0.125*di + 0.125*dj) + 0.125*dk) + c)
 *
 *  with c = src[i,j,k]  (c + c == 2.0*c exactly in IEEE754).
 *  Only interior points 1 <= i,j,k <= n-2 are written.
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

    testq   %rdi, %rdi
    jz      .Lexit

    addq    %rdi, %rdi                   /* rdi = 2 * tsteps half steps */
    movq    %rsi, %r15
    salq    $3, %r15                     /* r15 = 8 * n */

    vbroadcastsd .Lc0125(%rip), %ymm15   /* 0.125 in all four lanes */

    .p2align 4
.Lhalf:                                  /* one half step: rdx=src, rcx=dst */
    movl    $1, %r8d                     /* i = 1 */
    .p2align 4
.Li:
    movl    $1, %r9d                     /* j = 1 */
    .p2align 4
.Lj:
    /* ---- pointers for the source line (i,j) and its five neighbours ---- */
    movq    %r8, %r10
    imulq   %rsi, %r10                   /* i * n */
    addq    %r9, %r10                    /* i * n + j */
    imulq   %rsi, %r10                   /* (i * n + j) * n  : line start */
    leaq    (%rdx,%r10,8), %rax          /* src line (i ,j ,0) */
    leaq    (%rcx,%r10,8), %r14          /* dst line (i ,j ,0) */

    movq    %r15, %r10
    imulq   %rsi, %r10                   /* r10 = 8 * n * n : bytes per i plane */
    movq    %rax, %rbx
    subq    %r10, %rbx                   /* src line (i-1,j,0) */
    movq    %rax, %rbp
    addq    %r10, %rbp                   /* src line (i+1,j,0) */
    movq    %rax, %r12
    subq    %r15, %r12                   /* src line (i,j-1,0) */
    movq    %rax, %r13
    addq    %r15, %r13                   /* src line (i,j+1,0) */

    /* ---- bound of the 4-wide part: 1 + ((n-2) & -4) ---- */
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11

    movl    $1, %r10d                    /* k = 1 */
    cmpq    %r11, %r10
    jge     .Lscalar_init

    .p2align 4
.Lvec:
    vmovupd  (%rax,%r10,8), %ymm0        /* c = src[i,j,k .. k+3]      */
    vaddpd   %ymm0, %ymm0, %ymm4         /* c + c  == 2.0 * c          */

    vmovupd  (%rbp,%r10,8), %ymm1        /* src[i+1,j,k .. ]           */
    vsubpd   %ymm4, %ymm1, %ymm1         /*  - 2c                      */
    vmovupd  (%rbx,%r10,8), %ymm2        /* src[i-1,j,k .. ]           */
    vaddpd   %ymm2, %ymm1, %ymm1         /* di                         */

    vmovupd  (%r13,%r10,8), %ymm2        /* src[i,j+1,k .. ]           */
    vsubpd   %ymm4, %ymm2, %ymm2
    vmovupd  (%r12,%r10,8), %ymm3        /* src[i,j-1,k .. ]           */
    vaddpd   %ymm3, %ymm2, %ymm2         /* dj                         */

    vmovupd  8(%rax,%r10,8), %ymm3       /* src[i,j,k+1 .. ]           */
    vsubpd   %ymm4, %ymm3, %ymm3
    vmovupd  -8(%rax,%r10,8), %ymm5      /* src[i,j,k-1 .. ]           */
    vaddpd   %ymm5, %ymm3, %ymm3         /* dk                         */

    vmulpd   %ymm15, %ymm1, %ymm1        /* 0.125 * di                 */
    vmulpd   %ymm15, %ymm2, %ymm2        /* 0.125 * dj                 */
    vaddpd   %ymm2, %ymm1, %ymm1         /* +                          */
    vmulpd   %ymm15, %ymm3, %ymm3        /* 0.125 * dk                 */
    vaddpd   %ymm3, %ymm1, %ymm1         /* +                          */
    vaddpd   %ymm0, %ymm1, %ymm1         /* + c                        */
    vmovupd  %ymm1, (%r14,%r10,8)        /* dst[i,j,k .. k+3]          */

    addq     $4, %r10
    cmpq     %r11, %r10
    jl       .Lvec

    .p2align 4
.Lscalar_init:
    leaq    -1(%rsi), %r11               /* scalar bound: k < n-1      */
    .p2align 4
.Lscalar:
    cmpq    %r11, %r10
    jge     .Lline_done

    movsd   (%rax,%r10,8), %xmm0         /* c                          */
    movapd  %xmm0, %xmm4
    addsd   %xmm4, %xmm4                 /* c + c                      */

    movsd   (%rbp,%r10,8), %xmm1
    subsd   %xmm4, %xmm1
    addsd   (%rbx,%r10,8), %xmm1         /* di                         */

    movsd   (%r13,%r10,8), %xmm2
    subsd   %xmm4, %xmm2
    addsd   (%r12,%r10,8), %xmm2         /* dj                         */

    movsd   8(%rax,%r10,8), %xmm3
    subsd   %xmm4, %xmm3
    addsd   -8(%rax,%r10,8), %xmm3       /* dk                         */

    vmulsd  %xmm15, %xmm1, %xmm1         /* 0.125 * di                 */
    vmulsd  %xmm15, %xmm2, %xmm2         /* 0.125 * dj                 */
    addsd   %xmm2, %xmm1
    vmulsd  %xmm15, %xmm3, %xmm3         /* 0.125 * dk                 */
    addsd   %xmm3, %xmm1
    addsd   %xmm0, %xmm1                 /* + c                        */
    movsd   %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar

.Lline_done:
    incq    %r9                          /* next j                     */
    leaq    -1(%rsi), %r10
    cmpq    %r10, %r9                    /* j <= n-2 ?                 */
    jl      .Lj

    incq    %r8                          /* next i                     */
    leaq    -1(%rsi), %r10
    cmpq    %r10, %r8                    /* i <= n-2 ?                 */
    jl      .Li

    xchgq   %rdx, %rcx                   /* swap source and destination */
    decq    %rdi
    jnz     .Lhalf

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

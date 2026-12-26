/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * Timesteps of the explicit 3-D heat equation stencil over the interior
 * points 1 <= i,j,k <= n-2.  One step is
 *
 *   B(i,j,k) = A(i,j,k) + 0.125*(Di + Dj + Dk)
 *   Di = A(i+1,j,k) - 2*A(i,j,k) + A(i-1,j,k)   (similarly for j and k)
 *
 * followed by the identical update A <- stencil(B).  Boundary elements
 * are never written in either array.
 *
 * Element (i,j,k) is at byte offset ( (i*n + j)*n + k ) * 8.
 * Strides:  k -> 8 bytes,  j -> 8n bytes,  i -> 8n*n bytes.
 *
 * Layout of a sweep (one pass B<-stencil(A), then A<-stencil(B)):
 *   %r8  = istep  (8*n*n),  %r9  = -istep
 *   %r13 = jstep  (8*n),    %r14 = -jstep
 *   %r12 = number of full 4-double k-groups per row = (n-2)/4
 *   %r15 = scalar tail points per row            = (n-2) % 4
 *   %ymm15 = 0.125 broadcast (low lane doubles as the scalar constant)
 *   %rbx = source pointer of current (i,j) row, %r10 = current k pointer
 *   %rbp = dst - src, so the store address is simply the k pointer + %rbp
 */

    .text
    .globl heat3d
    .type  heat3d, @function
    .p2align 4

/* ---- one full interior sweep: dst = stencil(src) ----------------- */
.macro HEAT_PASS src, dst
    movq  \src, %rax                 /* source base S */
    movq  \dst, %rdx                 /* destination base D */

    leaq  (%rax,%r8,1), %rbx         /* S + istep        -> plane i=1 */
    addq  %r13, %rbx                 /* + jstep          -> row (1,1) */

    movq  %rdx, %rbp
    subq  %rax, %rbp                 /* delta = D - S */

    movq  %rsi, %rax
    subq  $2, %rax                   /* plane count = n - 2 */
.Lplane\@:
    movq  %rsi, %rdx
    subq  $2, %rdx                   /* row count = n - 2 */
.Lrow\@:
    leaq  8(%rbx), %r10              /* %r10 -> element (i, j, 1) */

    /* ---- full 4-double vector groups along k ---- */
    movq  %r12, %rcx
    testq %rcx, %rcx
    je    .Lktail\@
.Lkv\@:
    vmovupd  (%r10), %ymm0           /* c = A(i,j,k .. k+3) */
    vaddpd   %ymm0, %ymm0, %ymm1     /* 2c */
    vmovupd  (%r10,%r8,1), %ymm2     /* A(i+1) */
    vsubpd   %ymm1, %ymm2, %ymm2     /* A(i+1) - 2c */
    vmovupd  (%r10,%r9,1), %ymm3     /* A(i-1) */
    vaddpd   %ymm3, %ymm2, %ymm2     /* Di */
    vmovupd  (%r10,%r13,1), %ymm4    /* A(j+1) */
    vsubpd   %ymm1, %ymm4, %ymm4
    vmovupd  (%r10,%r14,1), %ymm5    /* A(j-1) */
    vaddpd   %ymm5, %ymm4, %ymm4     /* Dj */
    vmovupd  8(%r10), %ymm6          /* A(k+1) */
    vsubpd   %ymm1, %ymm6, %ymm6
    vmovupd  -8(%r10), %ymm7         /* A(k-1) */
    vaddpd   %ymm7, %ymm6, %ymm6     /* Dk */
    vaddpd   %ymm4, %ymm2, %ymm2     /* Di + Dj */
    vaddpd   %ymm6, %ymm2, %ymm2     /* + Dk */
    vmulpd   %ymm15, %ymm2, %ymm2    /* * 0.125 */
    vaddpd   %ymm0, %ymm2, %ymm2     /* + c */
    vmovupd  %ymm2, (%r10,%rbp,1)    /* dst(i,j,k .. k+3) */
    addq     $32, %r10
    decq     %rcx
    jne      .Lkv\@

    /* ---- scalar tail: the remaining (n-2) % 4 points ---- */
.Lktail\@:
    movq  %r15, %rcx
    testq %rcx, %rcx
    je    .LrowEnd\@
.Lkt\@:
    vmovsd   (%r10), %xmm0
    vaddsd   %xmm0, %xmm0, %xmm1
    vmovsd   (%r10,%r8,1), %xmm2
    vsubsd   %xmm1, %xmm2, %xmm2
    vmovsd   (%r10,%r9,1), %xmm3
    vaddsd   %xmm3, %xmm2, %xmm2     /* Di */
    vmovsd   (%r10,%r13,1), %xmm3
    vsubsd   %xmm1, %xmm3, %xmm4
    vmovsd   (%r10,%r14,1), %xmm3
    vaddsd   %xmm3, %xmm4, %xmm4     /* Dj */
    vmovsd   8(%r10), %xmm3
    vsubsd   %xmm1, %xmm3, %xmm5
    vmovsd   -8(%r10), %xmm3
    vaddsd   %xmm3, %xmm5, %xmm5     /* Dk */
    vaddsd   %xmm4, %xmm2, %xmm2
    vaddsd   %xmm5, %xmm2, %xmm2
    vmulsd   %xmm15, %xmm2, %xmm2
    vaddsd   %xmm0, %xmm2, %xmm2
    vmovsd   %xmm2, (%r10,%rbp,1)
    addq     $8, %r10
    decq     %rcx
    jne      .Lkt\@

.LrowEnd\@:
    addq  %r13, %rbx                 /* next row (j+1) */
    decq  %rdx
    jne   .Lrow\@
    leaq  (%rbx,%r13,2), %rbx        /* skip to plane i+1, row j=1 */
    decq  %rax
    jne   .Lplane\@
.endm

    .p2align 4
heat3d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $40, %rsp

    movq  %rdx, (%rsp)               /* keep A base on the stack */
    movq  %rcx, 8(%rsp)              /* keep B base on the stack */

    /* ---- strides ---- */
    movq  %rsi, %r13
    shlq  $3, %r13                   /* %r13 = jstep = 8n */
    movq  %r13, %r8
    imulq %rsi, %r8                  /* %r8  = istep = 8*n*n */
    movq  %r8, %r9
    negq  %r9                        /* %r9  = -istep */
    movq  %r13, %r14
    negq  %r14                       /* %r14 = -jstep */

    /* ---- k loop split counts (per row) ---- */
    movq  %rsi, %r12
    subq  $2, %r12
    shrq  $2, %r12                   /* %r12 = (n-2) / 4 */
    movq  %rsi, %r15
    subq  $2, %r15
    andq  $3, %r15                   /* %r15 = (n-2) % 4 */

    vbroadcastsd .Lc1(%rip), %ymm15  /* all lanes = 0.125 */

    testq %rdi, %rdi                 /* defensive (spec: tsteps >= 1) */
    je    .Lfin

.Lstep_loop:
    HEAT_PASS (%rsp), 8(%rsp)        /* B <- stencil(A) */
    HEAT_PASS 8(%rsp), (%rsp)        /* A <- stencil(B) */
    decq  %rdi
    jne   .Lstep_loop

.Lfin:
    addq  $40, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc1:
    .double 0.125

/* heat3d: 3-D explicit heat equation stencil (Polybench-style ordering)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For t = 1..tsteps:
 *   B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *              + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *              + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *              + A[i][j][k];
 *   then the same with A and B exchanged.
 *
 * Vectorized over k with AVX (4 doubles / iteration) plus a scalar tail.
 * Operation order per element is identical in both paths, so results are
 * bit-reproducible with the straightforward scalar formulation.
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function

/* ---------------------------------------------------------------------
 * One half-step: dst[interior] = stencil(src)
 *
 * Stack frame (set up by heat3d):
 *    0(%rsp) = A
 *    8(%rsp) = B
 *   16(%rsp) = n-2            (interior count per dimension)
 *   24(%rsp) = (n-2)*8 - 32   (last byte offset allowed for a 4-wide store)
 *
 * Registers:
 *   %rbp = n*n*8 (i stride, bytes)   %rbx = n*8 (j stride, bytes)
 *   %r12 = (n-2)*8 (k extent, bytes) %r13 = remaining time steps
 *   %r14/%r15 = src/dst plane pointers (i,0,0)
 *   %rsi = &src(i,j,1)   %rdi = &dst(i,j,1)
 *   %rcx = &src(i-1,j,1) %rdx = &src(i+1,j,1)
 *   %r8  = &src(i,j-1,1) %r9  = &src(i,j+1,1)
 *   %rax = byte offset along k    %r10/%r11 = i/j counters
 *   %ymm15 = { 0.125, ... }
 * ------------------------------------------------------------------- */
.macro HSTEP soff, doff
    movq    \soff(%rsp), %r14          /* src base */
    addq    %rbp, %r14                 /* -> plane i = 1 */
    movq    \doff(%rsp), %r15          /* dst base */
    addq    %rbp, %r15
    movq    16(%rsp), %r10             /* i counter = n-2 */

.Lip\@:
    movq    16(%rsp), %r11             /* j counter = n-2 */
    leaq    8(%r14,%rbx), %rsi         /* src center row, j = 1, k = 1 */
    leaq    8(%r15,%rbx), %rdi         /* dst row */
    movq    %rsi, %rcx
    subq    %rbp, %rcx                 /* i-1 */
    leaq    (%rsi,%rbp), %rdx          /* i+1 */
    leaq    8(%r14), %r8               /* j-1  ( = center - jstride ) */
    leaq    (%rsi,%rbx), %r9           /* j+1 */

.Ljp\@:
    xorl    %eax, %eax
    cmpq    24(%rsp), %rax
    jg      .Lsc\@                     /* not enough elements for a vector */

    /* ---- 4-wide AVX body ---- */
.Lvec\@:
    vmovupd (%rsi,%rax), %ymm0         /* c   = A[i][j][k]       */
    vaddpd  %ymm0, %ymm0, %ymm1        /* 2*c (exact)            */

    vmovupd (%rdx,%rax), %ymm2         /* A[i+1][j][k]           */
    vsubpd  %ymm1, %ymm2, %ymm2        /*  - 2*c                 */
    vaddpd  (%rcx,%rax), %ymm2, %ymm2  /*  + A[i-1][j][k]  = Di  */

    vmovupd (%r9,%rax), %ymm3          /* A[i][j+1][k]           */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r8,%rax), %ymm3, %ymm3   /*                  = Dj  */

    vmovupd 8(%rsi,%rax), %ymm4        /* A[i][j][k+1]           */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rsi,%rax), %ymm4, %ymm4/*                  = Dk  */

    vmulpd  %ymm15, %ymm2, %ymm2       /* 0.125*Di               */
    vmulpd  %ymm15, %ymm3, %ymm3       /* 0.125*Dj               */
    vmulpd  %ymm15, %ymm4, %ymm4       /* 0.125*Dk               */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2        /* + c                    */
    vmovupd %ymm2, (%rdi,%rax)

    addq    $32, %rax
    cmpq    24(%rsp), %rax
    jle     .Lvec\@

.Lsc\@:
    cmpq    %r12, %rax
    jge     .Lkd\@

    /* ---- scalar tail ---- */
.Lsl\@:
    vmovsd  (%rsi,%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rdx,%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rax), %xmm2, %xmm2

    vmovsd  (%r9,%rax), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r8,%rax), %xmm3, %xmm3

    vmovsd  8(%rsi,%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rsi,%rax), %xmm4, %xmm4

    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax)

    addq    $8, %rax
    cmpq    %r12, %rax
    jl      .Lsl\@

.Lkd\@:
    /* next j: advance every row pointer by one j stride */
    addq    %rbx, %rsi
    addq    %rbx, %rdi
    addq    %rbx, %rcx
    addq    %rbx, %rdx
    addq    %rbx, %r8
    addq    %rbx, %r9
    decq    %r11
    jnz     .Ljp\@

    /* next i */
    addq    %rbp, %r14
    addq    %rbp, %r15
    decq    %r10
    jnz     .Lip\@
.endm

/* ------------------------------------------------------------------- */
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, %r13                 /* tsteps (>= 1) */
    movq    %rdx, 0(%rsp)              /* A */
    movq    %rcx, 8(%rsp)              /* B */

    leaq    -2(%rsi), %rax             /* n-2 (>= 1) */
    movq    %rax, 16(%rsp)
    salq    $3, %rax                   /* (n-2)*8 */
    movq    %rax, %r12
    subq    $32, %rax                  /* vector-loop limit (may be < 0) */
    movq    %rax, 24(%rsp)

    leaq    0(,%rsi,8), %rbx           /* j stride = n*8 */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    movq    %rax, %rbp                 /* i stride = n*n*8 */

    vbroadcastsd .LC0(%rip), %ymm15    /* 0.125 in all lanes */

.Ltloop:
    HSTEP   0, 8                       /* A -> B */
    HSTEP   8, 0                       /* B -> A */
    decq    %r13
    jnz     .Ltloop

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits

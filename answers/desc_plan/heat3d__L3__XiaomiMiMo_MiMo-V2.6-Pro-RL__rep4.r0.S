/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * Layout: element (i,j,k) is at ((i*n + j)*n + k); k is the contiguous index.
 *   byte strides:  k -> 8   ,  j -> S_j = 8n   ,  i -> S_i = 8n*n
 *
 * Per time step there are two sweeps over the interior (1 <= i,j,k <= n-2):
 *     A -> B   and   then   B -> A
 * with   dst = src
 *            + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *            + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *            + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1]);
 * Boundaries are never stored to.
 *
 * Registers (System V AMD64):  rdi=tsteps, rsi=n, rdx=A, rcx=B.
 *
 * NOTE on the plan: it suggested (d2i+d2j+d2k)*0.125 added to the centre.
 * 0.125 is a power of two, but that shape is *not* bit-identical to the C
 * expression in general (the centre participates in every rounding step).
 * The code below therefore follows the literal C evaluation order: the centre
 * is accumulated with three separately scaled second differences.  2*centre is
 * produced by an exact vaddpd of the centre with itself; every neighbour load
 * is unaligned and stays inside the source array (chunk k..k+3 with 1 <= k and
 * k+3 <= n-2 makes the +/-8 neighbours reach only k-1 .. n-1).
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* r12 = number of sweeps = 2*tsteps */
        leaq    (%rdi,%rdi), %r12

        /* r15 = m = n-2 : interior points per dimension, all loop bounds */
        movq    %rsi, %r15
        subq    $2, %r15

        /* rbx = S_j = 8n ; rbp = S_i = 8n*n ; r13 = -S_j ; r14 = -S_i */
        leaq    (,%rsi,8), %rbx
        movq    %rbx, %rbp
        imulq   %rsi, %rbp
        movq    %rbx, %r13
        negq    %r13
        movq    %rbp, %r14
        negq    %r14

        /* ymm15 (and xmm15.lane0) = 0.125 = 0x3FC0000000000000 */
        movabsq $0x3FC0000000000000, %rax
        vmovq   %rax, %xmm0
        vbroadcastsd %xmm0, %ymm15

        /* rdi = array read this sweep, rsi = array written this sweep */
        movq    %rdx, %rdi
        movq    %rcx, %rsi

        testq   %r12, %r12
        jle     .Lepilogue

.Lsweep:
        /* r9  = &src[1][1][1] ,  r10 = &dst[1][1][1] */
        leaq    8(%rdi,%rbp), %r9
        addq    %rbx, %r9
        leaq    8(%rsi,%rbp), %r10
        addq    %rbx, %r10

        movq    %r15, %rax                  /* i loop: n-2 planes */
        testq   %rax, %rax
        jle     .LsweepEnd

.Lplane:
        movq    %r15, %rcx                  /* j loop: n-2 rows */

.Lrow:
        movq    %r9, %r8                    /* k pointers start at k = 1 */
        movq    %r10, %r11

        movq    %r15, %rdx
        shrq    $2, %rdx                    /* 4-wide vector chunks */
        je      .Ltail

        /* ---------- vector core: 4 consecutive k values ---------- */
.Lvec:
        vmovupd (%r8), %ymm0                /* centre c           */
        vaddpd  %ymm0, %ymm0, %ymm1         /* 2*c (exact)        */

        /* second difference along i */
        vmovupd (%r8,%rbp), %ymm2           /* src[i+1][j][k..k+3] */
        vsubpd  %ymm1, %ymm2, %ymm2         /* ... - 2c            */
        vmovupd (%r8,%r14), %ymm3           /* src[i-1][j][k..k+3] */
        vaddpd  %ymm3, %ymm2, %ymm2         /* d2i                 */
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* second difference along j */
        vmovupd (%r8,%rbx), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r8,%r13), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3         /* d2j */
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        /* second difference along k */
        vmovupd 8(%r8), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%r8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4         /* d2k */
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd %ymm0, (%r11)

        addq    $32, %r8
        addq    $32, %r11
        decq    %rdx
        jne     .Lvec

        /* ---------- scalar tail: (n-2) mod 4 points ---------- */
.Ltail:
        movq    %r15, %rdx
        andq    $3, %rdx
        je      .LrowEnd

.Lscalar:
        vmovsd  (%r8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%r8,%rbp), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r8,%r14), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  (%r8,%rbx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r8,%r13), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  8(%r8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  -8(%r8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  %xmm0, (%r11)

        addq    $8, %r8
        addq    $8, %r11
        decq    %rdx
        jne     .Lscalar

.LrowEnd:
        addq    %rbx, %r9                   /* next row  (S_j) */
        addq    %rbx, %r10
        decq    %rcx
        jne     .Lrow

        /* after n-2 rows the pointers sit at [i][n-1][1];
           + 2*S_j = 2*8n lands them at [i+1][1][1]   */
        leaq    (%r9,%rbx,2), %r9
        leaq    (%r10,%rbx,2), %r10
        decq    %rax
        jne     .Lplane

.LsweepEnd:
        xchgq   %rdi, %rsi                  /* swap read/write arrays */
        decq    %r12
        jne     .Lsweep

.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

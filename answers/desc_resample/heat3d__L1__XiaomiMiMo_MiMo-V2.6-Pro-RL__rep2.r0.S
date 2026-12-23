/* heat3d - x86-64 assembly (AT&T syntax), System V AMD64 ABI
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays, last index fastest:
 *   element (i,j,k) is at ((i*n + j)*n + k).
 * Only interior points (1 <= i,j,k <= n-2) are written; boundaries fixed.
 *
 * Identity used (exact same result, fewer operations):
 *   B = 0.25*C + 0.125*(Ai+ + Ai- + Aj+ + Aj- + Ak+ + Ak-)
 *     = 0.125*( 2*C + Ai+ + Ai- + Aj+ + Aj- + Ak+ + Ak- )
 *
 * Register convention inside the loops:
 *   %rbx  = row stride   (8*n)
 *   %r12  = plane stride (8*n*n)
 *   %r15  = n-2 (number of interior points along one axis)
 *   %r13  = base of A, %r14 = base of B
 *   %rbp  = tsteps counter
 *   stack slots (48 bytes):
 *     0(%rsp) = vector count per row, 8(%rsp) = scalar tail per row,
 *    16(%rsp) = i counter, 24(%rsp) = j counter,
 *    32(%rsp) = ib (src plane row (i,0)), 40(%rsp) = delta (dst - src)
 */

        .text

        /* SWEEP SBASE, DBASE : update interior of DBASE from interior of SBASE */
        .macro  SWEEP SBASE, DBASE
        movq    \DBASE, %r11
        subq    \SBASE, %r11            /* delta = dst - src            */
        movq    %r11, 40(%rsp)
        leaq    (\SBASE, %r12), %r11    /* row (i=1, j=0) of source     */
        movq    %r11, 32(%rsp)          /* ib                           */
        movq    %r15, 16(%rsp)          /* i_cnt = n-2                  */

1:                                       /* -------- i loop --------     */
        movq    32(%rsp), %rax          /* pm  : src row (i, j-1)       */
        leaq    (%rax, %rbx), %rdx      /* pc  : src row (i, j  )       */
        leaq    (%rdx, %rbx), %rsi      /* pp2 : src row (i, j+1)       */
        movq    %rdx, %rdi
        subq    %r12, %rdi              /* rd  : src row (i-1, j)       */
        movq    %rdx, %r8
        addq    %r12, %r8               /* ru  : src row (i+1, j)       */
        movq    40(%rsp), %r11
        leaq    (%rdx, %r11), %r9       /* out : dst row (i, j)         */
        movq    %r15, 24(%rsp)          /* j_cnt = n-2                  */

2:                                       /* -------- j loop --------     */
        movq    0(%rsp), %r10           /* vector iterations            */
        movq    $1, %rcx                /* k index                      */
        testq   %r10, %r10
        jz      4f

3:                                       /* ==== vectorised inner loop === */
        vmovups  -8(%rdx, %rcx, 8), %ymm0     /* (i,j,k-1 .. k+2)      */
        vmovups   8(%rdx, %rcx, 8), %ymm1     /* (i,j,k+1 .. k+4)      */
        vmovups  (%rdi, %rcx, 8), %ymm2       /* (i-1,j,k)             */
        vmovups  (%r8, %rcx, 8), %ymm3        /* (i+1,j,k)             */
        vmovups  (%rax, %rcx, 8), %ymm4       /* (i,j-1,k)             */
        vmovups  (%rsi, %rcx, 8), %ymm5       /* (i,j+1,k)             */
        vmovups  (%rdx, %rcx, 8), %ymm6       /* (i,j,k)               */

        vaddpd   %ymm1, %ymm0, %ymm0         /* ak- + ak+             */
        vaddpd   %ymm3, %ymm2, %ymm2         /* ai- + ai+             */
        vaddpd   %ymm5, %ymm4, %ymm4         /* aj- + aj+             */
        vaddpd   %ymm6, %ymm6, %ymm6         /* 2*C                   */
        vaddpd   %ymm2, %ymm0, %ymm0
        vaddpd   %ymm4, %ymm0, %ymm0
        vaddpd   %ymm6, %ymm0, %ymm0         /* sum6 + 2*C            */
        vmulpd   %ymm8, %ymm0, %ymm0         /* * 0.125               */
        vmovups  %ymm0, (%r9, %rcx, 8)

        addq     $4, %rcx
        decq     %r10
        jnz      3b

4:                                       /* ==== scalar tail (0..3 pts) == */
        movq     8(%rsp), %r10
        testq    %r10, %r10
        jz       6f
5:      vmovsd   -8(%rdx, %rcx, 8), %xmm0
        vaddsd    8(%rdx, %rcx, 8), %xmm0, %xmm0
        vmovsd   (%rdx, %rcx, 8), %xmm7
        vaddsd   %xmm7, %xmm7, %xmm7
        vaddsd   (%rdi, %rcx, 8), %xmm0, %xmm0
        vaddsd   (%r8, %rcx, 8), %xmm0, %xmm0
        vaddsd   (%rax, %rcx, 8), %xmm0, %xmm0
        vaddsd   (%rsi, %rcx, 8), %xmm0, %xmm0
        vaddsd   %xmm7, %xmm0, %xmm0
        vmulsd   %xmm8, %xmm0, %xmm0
        vmovsd   %xmm0, (%r9, %rcx, 8)
        addq     $1, %rcx
        decq     %r10
        jnz      5b

6:                                       /* ==== roll to the next j ====   */
        movq     %rdx, %rax             /* pm  = pc                      */
        movq     %rsi, %rdx             /* pc  = pp2                     */
        addq     %rbx, %rsi             /* pp2 = pp2 + row stride        */
        addq     %rbx, %rdi             /* rd  = rd  + row stride        */
        addq     %rbx, %r8              /* ru  = ru  + row stride        */
        addq     %rbx, %r9              /* out = out + row stride        */
        decq     24(%rsp)
        jnz      2b

        addq     %r12, 32(%rsp)         /* next i plane                  */
        decq     16(%rsp)
        jnz      1b
        .endm


        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:                                 /* rdi=tsteps, rsi=n, rdx=A, rcx=B */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        movq    %rdi, %rbp              /* tsteps                        */
        movq    %rdx, %r13              /* A                             */
        movq    %rcx, %r14              /* B                             */

        leaq    -2(%rsi), %r15          /* n-2                           */
        movq    %rsi, %rbx
        shlq    $3, %rbx                /* row stride  = 8*n             */
        movq    %rbx, %r12
        imulq   %rsi, %r12              /* plane stride = 8*n*n          */

        movq    %r15, %r10
        shrq    $2, %r10
        movq    %r10, 0(%rsp)           /* vector count  = (n-2) >> 2    */
        movq    %r15, %r10
        andq    $3, %r10
        movq    %r10, 8(%rsp)           /* scalar tail  = (n-2) & 3      */

        vbroadcastsd .LC0125(%rip), %ymm8    /* 0.125 x 4               */

        testq   %rbp, %rbp
        jle     .Ldone

.Ltsteps:
        SWEEP   %r13, %r14              /* B <- A                        */
        SWEEP   %r14, %r13              /* A <- B                        */
        decq    %rbp
        jnz     .Ltsteps

.Ldone:
        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC0125:
        .double 0.125

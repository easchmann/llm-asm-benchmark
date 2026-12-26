/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  A and B are n x n x n arrays of double with the k index contiguous:
 *      element (i,j,k) lives at byte offset ((i*n + j)*n + k)*8
 *
 *  Each of the `tsteps` repetitions performs two sweeps
 *      B(i,j,k) = A(i,j,k) + 0.125*[ A(i-1,j,k) + A(i+1,j,k)
 *                                  + A(i,j-1,k) + A(i,j+1,k)
 *                                  + A(i,j,k-1) + A(i,j,k+1)
 *                                  - 6*A(i,j,k) ]
 *      A(i,j,k) = same formula with A and B exchanged
 *  for 1 <= i,j,k <= n-2.  The boundary of both arrays is never written.
 *
 *  Equivalently:
 *      X(i,j,k) = 0.125 * ( sum of the 6 neighbours + 2*centre ).
 *
 *  Implementation
 *  --------------
 *  k is the contiguous index, so each row is processed with 4-wide AVX
 *  vectors (and a scalar tail of 0..3 elements).  Every neighbour is a plain
 *  load at a fixed byte offset of the current element pointer:
 *      k-1      -8          k+1      +8
 *      j-1      -8*n        j+1      +8*n
 *      i-1      -8*n*n      i+1      +8*n*n
 *
 *  Only SSE2 / AVX / AVX2 instructions are used and no function is called.
 */

        .text
        .p2align 4

        .globl  heat3d
        .type   heat3d, @function

/* ---------------------------------------------------------------------
 * SWEEP : one half sweep src -> dst over all interior points.
 *
 * On entry of the macro:
 *   %r8   = &src[i][1][1]   (plane pointer, advanced by 8*n*n per plane)
 *   %r9   = &dst[i][1][1]
 *   %r12  =  8*n      %r13 = -8*n       (j stride)
 *   %r14  =  8*n*n    %r15 = -8*n*n     (i stride)
 *   %rsi  = (n-2)/4   (4-wide vector blocks per row)
 *   %rdi  = (n-2)%4   (scalar elements left in the row)
 *   24(%rsp) = n-2    (rows per plane and number of planes)
 *   %ymm6 = 0.125 broadcast to all four lanes
 *
 * Clobbers: %rax, %rbx, %rcx, %rdx, %r10, %r11
 * ------------------------------------------------------------------- */
        .macro  SWEEP
        movq    24(%rsp), %rbx              /* plane counter = n-2       */
1:
        movq    %r8, %rax                   /* src row pointer           */
        movq    %r9, %rdx                   /* dst row pointer           */
        movq    24(%rsp), %rcx              /* row counter   = n-2       */
2:
        movq    %rsi, %r10
        testq   %r10, %r10
        je      4f
3:
        /* ---- 4 interior k elements at a time ---- */
        vmovupd (%rax), %ymm0               /* centre                    */
        vmovupd -8(%rax), %ymm1             /* k-1                       */
        vaddpd  8(%rax), %ymm1, %ymm1       /* (k-1) + (k+1)             */
        vmovupd (%rax,%r12), %ymm2          /* j+1                       */
        vaddpd  (%rax,%r13), %ymm2, %ymm2   /* (j+1) + (j-1)             */
        vmovupd (%rax,%r14), %ymm3          /* i+1                       */
        vaddpd  (%rax,%r15), %ymm3, %ymm3   /* (i+1) + (i-1)             */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1         /* sum of the 6 neighbours   */
        vaddpd  %ymm0, %ymm0, %ymm0         /* 2*centre                  */
        vaddpd  %ymm0, %ymm1, %ymm1         /* sum + 2*centre            */
        vmulpd  %ymm6, %ymm1, %ymm1         /* * 0.125                   */
        vmovupd %ymm1, (%rdx)               /* interior store only       */
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jne     3b
4:
        movq    %rdi, %r11
        testq   %r11, %r11
        je      6f
5:
        /* ---- scalar tail (0..3 elements) ---- */
        vmovsd  -8(%rax), %xmm1
        addsd   8(%rax), %xmm1              /* (k-1) + (k+1)             */
        vmovsd  (%rax,%r12), %xmm2
        addsd   (%rax,%r13), %xmm2          /* (j+1) + (j-1)             */
        vmovsd  (%rax,%r14), %xmm3
        addsd   (%rax,%r15), %xmm3          /* (i+1) + (i-1)             */
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1                /* sum of the 6 neighbours   */
        vmovsd  (%rax), %xmm0
        addsd   %xmm0, %xmm0                /* 2*centre                  */
        addsd   %xmm0, %xmm1
        mulsd   %xmm6, %xmm1                /* * 0.125                   */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jne     5b
6:
        /*
         *  The row pointer has already advanced past all n-2 interior
         *  elements, i.e. it now points at k = n-1 of the current row.
         *  The next row starts at k = 1 of the next row, which is exactly
         *  2 doubles (16 bytes) further on  =  8*n - 8*(n-2).
         */
        addq    $16, %rax
        addq    $16, %rdx
        decq    %rcx
        jne     2b

        addq    %r14, %r8                   /* next plane                */
        addq    %r14, %r9
        decq    %rbx
        jne     1b
        .endm

/* ------------------------------------------------------------------- */
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp                   /* 6 pushes + 56 keeps sp 16B aligned */

        movq    %rdx, (%rsp)                /* saved A base              */
        movq    %rcx, 8(%rsp)               /* saved B base              */
        movq    %rdi, 16(%rsp)              /* saved tsteps              */

        /* ---- byte strides ---- */
        movq    %rsi, %r12
        shlq    $3, %r12                    /* r12 = 8*n   (j stride)    */
        movq    %r12, %r13
        negq    %r13                        /* r13 = -8*n                */
        movq    %rsi, %rax
        imulq   %rsi, %rax                  /* n*n                       */
        shlq    $3, %rax                    /* 8*n*n (i stride)          */
        movq    %rax, %r14
        movq    %rax, %r15
        negq    %r15                        /* r15 = -8*n*n              */

        /* ---- interior extent ---- */
        leaq    -2(%rsi), %rcx              /* rcx = n-2                 */
        movq    %rcx, 24(%rsp)              /* rows per plane / planes   */
        movq    %rcx, %rsi
        shrq    $2, %rsi                    /* (n-2)/4 vector blocks     */
        andq    $3, %rcx                    /* (n-2)%4 tail elements     */
        movq    %rcx, %rdi

        vbroadcastsd .LC0(%rip), %ymm6      /* 0.125                     */

        movq    16(%rsp), %rbp              /* time step counter         */

        .p2align 4
.Ltstep:
        /* =================== sweep A -> B =================== */
        movq    (%rsp), %r8                 /* &A[1][1][1]               */
        leaq    8(%r8,%r14), %r8            /* +8*n*n + 8                */
        addq    %r12, %r8                   /* +8*n                      */
        movq    8(%rsp), %r9                /* &B[1][1][1]               */
        leaq    8(%r9,%r14), %r9
        addq    %r12, %r9
        SWEEP

        /* =================== sweep B -> A =================== */
        movq    8(%rsp), %r8                /* &B[1][1][1]               */
        leaq    8(%r8,%r14), %r8
        addq    %r12, %r8
        movq    (%rsp), %r9                 /* &A[1][1][1]               */
        leaq    8(%r9,%r14), %r9
        addq    %r12, %r9
        SWEEP

        decq    %rbp
        jne     .Ltstep

        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

/* ------------------------- constants ------------------------- */
        .section        .rodata
        .p2align 3
.LC0:
        .double 0.125

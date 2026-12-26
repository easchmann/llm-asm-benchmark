/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  A and B are n x n x n arrays, element (i,j,k) lives at
 *  byte offset ((i*n + j)*n + k)*8.
 *
 *  Each of the `tsteps` repetitions does two sweeps:
 *      B <- B(i,j,k) = A(i,j,k) + 0.125 * ( d2/di2 + d2/dj2 + d2/dk2 ) of A
 *      A <- the same done starting from B
 *  Only interior points 1 <= i,j,k <= n-2 are written; the boundary of both
 *  arrays is left untouched.
 *
 *  This is equivalent to
 *      X = 0.25*centre + 0.125*(sum of the 6 neighbours)
 *         = 0.125*(sum of the 6 neighbours + 2*centre)
 *
 *  Strategy: the k axis is contiguous, so each row is processed with 256-bit
 *  AVX loads/stores of 4 doubles at a time; the (at most 3) remaining
 *  elements of every row are done with scalar code.  Neighbours along k are
 *  at -8 / +8 bytes, along j at +/- 8*n bytes, along i at +/- 8*n*n bytes,
 *  so all six neighbours are plain loads from fixed offsets of the current
 *  row pointer.  Only SSE2 and AVX instructions are used.
 */

        .text
        .p2align 4

        .globl  heat3d
        .type   heat3d, @function

/*
 * ---- one sweep -------------------------------------------------------
 *  registers on entry:
 *      %r8  = pointer to src[1][1][1]     (element (1,1,1) of source)
 *      %r9  = pointer to dst[1][1][1]
 *      %r12 = +8*n        %r13 = -8*n          (row stride)
 *      %r14 = +8*n*n      %r15 = -8*n*n        (plane stride)
 *      %rsi = (n-2)/4     (number of 4-wide vector blocks per row)
 *      %rdi = (n-2) % 4   (scalar tail per row)
 *      %ymm6 = 0.125 broadcast
 *      24(%rsp) = n-2 (number of rows/planes in the loops)
 *  The macro does not clobber %rbp, %rsi, %rdi, %r8/%r9 setup registers
 *  (it uses them), so it can be used twice inside the time loop.
 */
        .macro  SWEEP_BODY
        movq    24(%rsp), %rbx          /* plane counter  = n-2           */
1:
        movq    %r8, %rax               /* src row pointer                */
        movq    %r9, %rdx               /* dst row pointer                */
        movq    24(%rsp), %rcx          /* row counter   = n-2           */
2:
        movq    %rsi, %r10
        testq   %r10, %r10
        je      4f                      /* no full vector block          */
3:
        /* ---- 4 interior k elements at a time ---- */
        vmovupd (%rax), %ymm0           /* centre                        */
        vmovupd -8(%rax), %ymm1         /* k-1 slice                     */
        vaddpd  8(%rax), %ymm1, %ymm1   /* (k-1) + (k+1)                 */
        vmovupd (%rax,%r12), %ymm2      /* j+1 slice                     */
        vaddpd  (%rax,%r13), %ymm2, %ymm2 /* (j+1) + (j-1)               */
        vmovupd (%rax,%r14), %ymm3      /* i+1 slice                     */
        vaddpd  (%rax,%r15), %ymm3, %ymm3 /* (i+1) + (i-1)               */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1     /* sum of the 6 neighbours       */
        vaddpd  %ymm0, %ymm0, %ymm0     /* 2*centre                      */
        vaddpd  %ymm0, %ymm1, %ymm1     /* sum + 2*centre                */
        vmulpd  %ymm6, %ymm1, %ymm1     /* * 0.125                       */
        vmovupd %ymm1, (%rdx)           /* store interior only           */
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jne     3b
4:
        movq    %rdi, %r11
        testq   %r11, %r11
        je      6f                      /* nothing left of this row      */
5:
        /* ---- scalar tail (1..3 elements) ---- */
        vmovsd  (%rax), %xmm0           /* centre                        */
        vmovsd  -8(%rax), %xmm1
        addsd   8(%rax), %xmm1          /* (k-1) + (k+1)                 */
        vmovsd  (%rax,%r12), %xmm2
        addsd   (%rax,%r13), %xmm2      /* (j+1) + (j-1)                 */
        vmovsd  (%rax,%r14), %xmm3
        addsd   (%rax,%r15), %xmm3      /* (i+1) + (i-1)                 */
        addsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1            /* sum of the 6 neighbours       */
        addsd   %xmm0, %xmm0            /* 2*centre                      */
        addsd   %xmm0, %xmm1
        mulsd   %xmm6, %xmm1            /* * 0.125                       */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jne     5b
6:
        addq    %r12, %rax              /* next row of this plane        */
        addq    %r12, %rdx
        decq    %rcx
        jne     2b
        addq    %r14, %r8               /* next plane                    */
        addq    %r14, %r9
        decq    %rbx
        jne     1b
        .endm

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp               /* 6 pushes + 56 = 16-byte keep  */

        movq    %rdx, (%rsp)            /* saved A base                  */
        movq    %rcx, 8(%rsp)           /* saved B base                  */
        movq    %rdi, 16(%rsp)          /* tsteps                        */

        /* ---- strides ---- */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = 8*n  (row stride)       */
        movq    %r12, %r13
        negq    %r13                    /* r13 = -8*n                    */
        movq    %rsi, %rax
        imulq   %rsi, %rax              /* n*n                           */
        shlq    $3, %rax                /* 8*n*n (plane stride)          */
        movq    %rax, %r14
        movq    %rax, %r15
        negq    %r15                    /* r15 = -8*n*n                  */

        /* ---- loop limits ---- */
        leaq    -2(%rsi), %rax          /* n-2                           */
        movq    %rax, 24(%rsp)          /* interior extent               */
        movq    %rax, %rsi
        shrq    $2, %rsi                /* rsi = (n-2)/4 vector blocks   */
        andq    $3, %rax                /* rax = (n-2)%4 tail elements   */
        movq    %rax, %rdi

        vbroadcastsd .LC0(%rip), %ymm6  /* 0.125 in all lanes            */

        movq    16(%rsp), %rbp          /* time step counter             */

        .p2align 4
.Ltstep:
        /* ================= sweep A -> B ================= */
        movq    (%rsp), %r8             /* &A[1][1][1]                   */
        leaq    8(%r8,%r14), %r8
        addq    %r12, %r8
        movq    8(%rsp), %r9            /* &B[1][1][1]                   */
        leaq    8(%r9,%r14), %r9
        addq    %r12, %r9
        SWEEP_BODY

        /* ================= sweep B -> A ================= */
        movq    8(%rsp), %r8            /* &B[1][1][1]                   */
        leaq    8(%r8,%r14), %r8
        addq    %r12, %r8
        movq    (%rsp), %r9             /* &A[1][1][1]                   */
        leaq    8(%r9,%r14), %r9
        addq    %r12, %r9
        SWEEP_BODY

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

/* ---------------- constants ---------------- */
        .section        .rodata
        .p2align 3
.LC0:
        .double 0.125

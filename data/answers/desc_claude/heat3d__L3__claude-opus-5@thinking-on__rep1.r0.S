/* heat3d: PolyBench-style 3-D heat stencil, AVX implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * for t = 1..tsteps:
 *   for 1<=i,j,k<=n-2:
 *     B[i][j][k] = 0.125*(A[i+1][j][k] - 2.0*A[i][j][k] + A[i-1][j][k])
 *                + 0.125*(A[i][j+1][k] - 2.0*A[i][j][k] + A[i][j-1][k])
 *                + 0.125*(A[i][j][k+1] - 2.0*A[i][j][k] + A[i][j][k-1])
 *                + A[i][j][k];
 *   same again with the roles of A and B exchanged.
 *
 * Operation order is kept identical to the C expression above so that the
 * floating point results are bit-identical:
 *      two = 2.0*c
 *      t1  = 0.125*((ip - two) + im)
 *      t2  = 0.125*((jp - two) + jm)
 *      t3  = 0.125*((kp - two) + km)
 *      out = ((t1 + t2) + t3) + c
 *
 * Register usage (inside the sweeps):
 *   %rdi tsteps counter      %rsi n-2 (trip count)
 *   %r8  src base            %r9  dst base
 *   %r10 n*8 (j stride)      %r11 n*n*8 (i stride)
 *   %r13 -n*n*8              %r15 -n*8
 *   %rbp dst-src byte delta  %rbx src pointer to (i,1,1)
 *   %r14 src pointer to (i,j,1)   %r12 running src pointer (i,j,k)
 *   %rcx i counter           %rdx j counter        %rax k counter
 *   %ymm14 = 0.125 (x4)      %ymm15 = 2.0 (x4)
 */

        .text

/* ------------------------------------------------------------------ */
/* One full sweep src (%r8) -> dst (%r9)                              */
/* ------------------------------------------------------------------ */
        .macro  SWEEP
        movq    %r9, %rbp                 /* rbp = dst - src          */
        subq    %r8, %rbp
        leaq    8(%r8,%r11), %rbx         /* &src[1][0][1]            */
        addq    %r10, %rbx                /* &src[1][1][1]            */
        movq    %rsi, %rcx                /* i loop count = n-2       */
.Li\@:
        movq    %rbx, %r14                /* row pointer (i,j=1,1)    */
        movq    %rsi, %rdx                /* j loop count = n-2       */
.Lj\@:
        movq    %r14, %r12                /* k pointer (i,j,1)        */
        movq    %rsi, %rax                /* k loop count = n-2       */
        cmpq    $4, %rax
        jb      .Ltail\@

        /* ---- vector part: 4 doubles per iteration ---- */
.Lv\@:
        vmovupd (%r12), %ymm0                   /* c                  */
        vmulpd  %ymm15, %ymm0, %ymm1            /* two = 2.0*c        */

        vmovupd (%r12,%r11), %ymm2              /* A[i+1][j][k]       */
        vsubpd  %ymm1, %ymm2, %ymm2             /* ip - two           */
        vaddpd  (%r12,%r13), %ymm2, %ymm2       /* + A[i-1][j][k]     */
        vmulpd  %ymm14, %ymm2, %ymm2            /* * 0.125            */

        vmovupd (%r12,%r10), %ymm3              /* A[i][j+1][k]       */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%r15), %ymm3, %ymm3       /* + A[i][j-1][k]     */
        vmulpd  %ymm14, %ymm3, %ymm3

        vmovupd 8(%r12), %ymm4                  /* A[i][j][k+1]       */
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r12), %ymm4, %ymm4          /* + A[i][j][k-1]     */
        vmulpd  %ymm14, %ymm4, %ymm4

        vaddpd  %ymm3, %ymm2, %ymm2             /* t1 + t2            */
        vaddpd  %ymm4, %ymm2, %ymm2             /* + t3               */
        vaddpd  %ymm0, %ymm2, %ymm2             /* + c                */
        vmovupd %ymm2, (%r12,%rbp)              /* store to dst       */

        addq    $32, %r12
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lv\@

.Ltail\@:
        testq   %rax, %rax
        jz      .Lkdone\@

        /* ---- scalar remainder ---- */
.Ls\@:
        vmovsd  (%r12), %xmm0                   /* c                  */
        vmulsd  %xmm15, %xmm0, %xmm1            /* two = 2.0*c        */

        vmovsd  (%r12,%r11), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r12,%r13), %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2

        vmovsd  (%r12,%r10), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%r15), %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3

        vmovsd  8(%r12), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r12), %xmm4, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rbp)

        addq    $8, %r12
        decq    %rax
        jnz     .Ls\@

.Lkdone\@:
        addq    %r10, %r14                /* next j row               */
        decq    %rdx
        jnz     .Lj\@

        addq    %r11, %rbx                /* next i plane             */
        decq    %rcx
        jnz     .Li\@
        .endm

/* ------------------------------------------------------------------ */
        .globl  heat3d
        .type   heat3d, @function
        .align  16
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        movq    %rdx, %r8                 /* src = A                  */
        movq    %rcx, %r9                 /* dst = B                  */

        movq    %rsi, %r10
        shlq    $3, %r10                  /* stride_j = n*8           */
        movq    %r10, %r11
        imulq   %rsi, %r11                /* stride_i = n*n*8         */
        movq    %r11, %r13
        negq    %r13                      /* -stride_i                */
        movq    %r10, %r15
        negq    %r15                      /* -stride_j                */
        subq    $2, %rsi                  /* trip count n-2 (>=1)     */

        vbroadcastsd .Lconst_eighth(%rip), %ymm14
        vbroadcastsd .Lconst_two(%rip), %ymm15

.Ltloop:
        SWEEP                             /* A -> B                   */
        xchgq   %r8, %r9
        SWEEP                             /* B -> A                   */
        xchgq   %r8, %r9                  /* restore src=A, dst=B     */
        decq    %rdi
        jnz     .Ltloop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  16
.Lconst_eighth:
        .double 0.125
.Lconst_two:
        .double 2.0

        .section .note.GNU-stack,"",@progbits

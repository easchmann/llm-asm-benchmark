/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax), AVX / AVX2.
 *
 * Layout: element (i,j,k) of an array is at index (i*n + j)*n + k, i.e.
 * byte offset i*I + j*J + k*8 with
 *          J = 8*n          (row stride)
 *          I = 8*n*n        (plane stride)
 *
 * Per timestep the reference performs two sweeps
 *      sweep 1 :  B <- f(A)
 *      sweep 2 :  A <- f(B)
 * where f(stencil) is
 *   c + 0.125*(plus_i  - 2*c + minus_i)
 *     + 0.125*(plus_j  - 2*c + minus_j)
 *     + 0.125*(plus_k  - 2*c + minus_k)
 * evaluated strictly left to right (no re-association, no FMA), so results
 * are bit-identical to the C expression.
 *
 * One single sweep body is executed 2*tsteps times; after every sweep the two
 * array base pointers (kept in the stack slots) are exchanged, so the final
 * result lands in A exactly as in the reference.
 *
 * Vectorised over k (contiguous) with 4 doubles per YMM register plus a
 * scalar remainder of 0..3 columns per row; the scalar path performs the very
 * same IEEE operations in the same order.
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
        subq    $16, %rsp              /* [rsp]  = base of current source  */
                                       /* [rsp+8]= base of current target  */

        cmpq    $1, %rdi               /* tsteps < 1 : nothing to do       */
        jl      .Lepilogue
        cmpq    $3, %rsi               /* n < 3      : nothing to do       */
        jl      .Lepilogue

        movq    %rdx, (%rsp)           /* initial source = A               */
        movq    %rcx, 8(%rsp)          /* initial target = B               */

        leaq    0(,%rsi,8), %r9        /* r9 = J = 8*n                     */
        movq    %r9, %r8
        imulq   %rsi, %r8              /* r8 = I = 8*n*n                   */

        leaq    .Lcst(%rip), %rax
        vbroadcastsd    (%rax), %ymm14 /* ymm14 = 0.125  (vector)          */
        vbroadcastsd    8(%rax), %ymm15/* ymm15 = 2.0    (vector)          */
        vmovsd          (%rax), %xmm12 /* xmm12 = 0.125  (scalar)          */
        vmovsd         8(%rax), %xmm13 /* xmm13 = 2.0    (scalar)          */

        addq    %rdi, %rdi             /* number of sweeps = 2*tsteps      */

/* ------------------------------------------------------------------ *
 *  Registers:                                                        *
 *   rsi = n, r8 = I, r9 = J, rdi = remaining sweeps                  *
 *   rcx = i counter, rdx = j counter                                 *
 *   rbx  = source row (i,j)     r12 = source row (i,j-1)             *
 *   r13  = source row (i,j+1)   r14 = source row (i-1,j)             *
 *   r15  = source row (i+1,j)   rbp = target row (i,j)               *
 *   r11  = byte offset of the current column k inside the row        *
 *   r10  = vector chunk counter, rax = scalar tail counter           *
 *   ymm14/ymm15 = 0.125 / 2.0,  xmm12/xmm13 = the same scalars       *
 * ------------------------------------------------------------------ */

.Lsweep:
        /* --- pointers for the first interior row (i=1, j=1) --- */
        movq    (%rsp), %rbx           /* source base                    */
        movq    8(%rsp), %rbp          /* target base                    */
        addq    %r8, %rbx              /* + I          (i = 1)           */
        addq    %r9, %rbx              /* + J          (j = 1)           */
        addq    %r8, %rbp
        addq    %r9, %rbp
        movq    %rbx, %r12
        subq    %r9, %r12              /* row (i,j-1)                    */
        movq    %rbx, %r13
        addq    %r9, %r13              /* row (i,j+1)                    */
        movq    %rbx, %r14
        subq    %r8, %r14              /* plane (i-1,j)                  */
        movq    %rbx, %r15
        addq    %r8, %r15              /* plane (i+1,j)                  */

        movq    %rsi, %rcx
        subq    $2, %rcx               /* i counter = n-2                */

/* ================================================================== *
 *  plane loop : i = 1 .. n-2
 * ================================================================== */
.Lplane:
        movq    %rsi, %rdx
        subq    $2, %rdx               /* j counter = n-2                */

/* ================================================================== *
 *  row loop : j = 1 .. n-2     (all pointers address row (i,j))
 * ================================================================== */
.Lrow:
        movq    %rsi, %rax
        subq    $2, %rax               /* m = n-2 interior columns       */
        movq    %rax, %r10
        sarq    $2, %r10               /* r10 = m >> 2  (vector chunks)  */
        andq    $3, %rax               /* rax = m & 3   (scalar tail)    */
        movq    $8, %r11               /* byte offset of column k = 1    */
        testq   %r10, %r10
        je      .Ltail

/* ------------------------------------------------------------------ *
 *  vector part: 4 columns of k per iteration
 * ------------------------------------------------------------------ */
.Lchunk:
        vmovupd         (%rbx,%r11), %ymm0      /* c      = A[i][j][k]    */
        vmovupd        8(%rbx,%r11), %ymm1      /* pk     = A[i][j][k+1]  */
        vmovupd       -8(%rbx,%r11), %ymm2      /* mk     = A[i][j][k-1]  */
        vmovupd         (%r12,%r11), %ymm3      /* mj     = A[i][j-1][k]  */
        vmovupd         (%r13,%r11), %ymm4      /* pj     = A[i][j+1][k]  */
        vmovupd         (%r14,%r11), %ymm5      /* mi     = A[i-1][j][k]  */
        vmovupd         (%r15,%r11), %ymm6      /* pi     = A[i+1][j][k]  */

        vmulpd  %ymm15, %ymm0, %ymm7            /* t = 2*c                */
        vsubpd  %ymm7, %ymm6, %ymm6             /* pi - t                 */
        vaddpd  %ymm5, %ymm6, %ymm6             /* pi - t + mi            */
        vsubpd  %ymm7, %ymm4, %ymm4             /* pj - t                 */
        vaddpd  %ymm3, %ymm4, %ymm4             /* pj - t + mj            */
        vsubpd  %ymm7, %ymm1, %ymm1             /* pk - t                 */
        vaddpd  %ymm2, %ymm1, %ymm1             /* pk - t + mk            */
        vmulpd  %ymm14, %ymm6, %ymm6            /* 0.125 * dI             */
        vmulpd  %ymm14, %ymm4, %ymm4            /* 0.125 * dJ             */
        vmulpd  %ymm14, %ymm1, %ymm1            /* 0.125 * dK             */
        vaddpd  %ymm6, %ymm0, %ymm0             /* c + 0.125*dI           */
        vaddpd  %ymm4, %ymm0, %ymm0             /*     + 0.125*dJ         */
        vaddpd  %ymm1, %ymm0, %ymm0             /*     + 0.125*dK         */
        vmovupd %ymm0, (%rbp,%r11)              /* store target           */

        addq    $32, %r11                       /* next 4 columns         */
        decq    %r10
        jnz     .Lchunk

/* ------------------------------------------------------------------ *
 *  scalar remainder: 0..3 columns
 * ------------------------------------------------------------------ */
.Ltail:
        testq   %rax, %rax
        je      .Lrow_next

.Ltail_loop:
        vmovsd          (%rbx,%r11), %xmm0
        vmovsd         8(%rbx,%r11), %xmm1
        vmovsd        -8(%rbx,%r11), %xmm2
        vmovsd          (%r12,%r11), %xmm3
        vmovsd          (%r13,%r11), %xmm4
        vmovsd          (%r14,%r11), %xmm5
        vmovsd          (%r15,%r11), %xmm6

        vmulsd  %xmm13, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vsubsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm12, %xmm6, %xmm6
        vmulsd  %xmm12, %xmm4, %xmm4
        vmulsd  %xmm12, %xmm1, %xmm1
        vaddsd  %xmm6, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%r11)

        addq    $8, %r11
        decq    %rax
        jnz     .Ltail_loop

/* ------------------------------------------------------------------ *
 *  next row: all six pointers step by one row (J bytes)
 * ------------------------------------------------------------------ */
.Lrow_next:
        addq    %r9, %rbx
        addq    %r9, %r12
        addq    %r9, %r13
        addq    %r9, %r14
        addq    %r9, %r15
        addq    %r9, %rbp
        decq    %rdx
        jnz     .Lrow

/* ------------------------------------------------------------------ *
 *  next plane: the pointers now sit on row (i, n-1); row (i+1, 1) is
 *  two rows further in the flat layout (n*J = I), i.e. + 2*J.
 * ------------------------------------------------------------------ */
        leaq    (%r9,%r9), %rax        /* rax = 2*J                      */
        addq    %rax, %rbx
        addq    %rax, %r12
        addq    %rax, %r13
        addq    %rax, %r14
        addq    %rax, %r15
        addq    %rax, %rbp
        decq    %rcx
        jnz     .Lplane

/* ------------------------------------------------------------------ *
 *  sweep finished: exchange source and target for the next sweep
 * ------------------------------------------------------------------ */
        movq    (%rsp), %rax
        movq    8(%rsp), %r10
        movq    %rax, 8(%rsp)
        movq    %r10, (%rsp)
        decq    %rdi
        jnz     .Lsweep

.Lepilogue:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  16
.Lcst:
        .double 0.125
        .double 2.0

        .section .note.GNU-stack,"",@progbits

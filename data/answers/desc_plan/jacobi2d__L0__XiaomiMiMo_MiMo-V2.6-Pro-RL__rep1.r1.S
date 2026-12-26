/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *
 * One time step = two identical 5-point stencil sweeps:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i,j <= n-2.  Rows/columns 0 and n-1 are read-only boundary data.
 *
 * Row-major layout, row pitch = 8*n bytes.
 *
 * The sweep body lives in one assembler macro that is defined BEFORE its uses
 * and expanded INLINE twice (A->B and B->A), so no call instruction is emitted
 * and no other function is used.  Numeric local labels (1:,2:,...) are used
 * inside the macro so that repeated expansion is safe.
 *
 * The sums are computed in exactly the order of the C expression
 * (((c+l)+r)+d)+u and multiplied once by 0.2 (no FMA, no reassociation), so
 * the double rounding matches the reference computation.
 *
 * Vectorisation: AVX (4 doubles) for the bulk of each row, a 128-bit (2
 * double) step and a scalar step for at most 3 leftover columns.  All
 * loads/stores are unaligned, since A/B may be only 8-byte aligned and j=1 is
 * never 32-byte aligned.
 */

        .text

/*
 * One sweep: for i = 1..n-2, for j = 1..n-2
 *            D[i][j] = 0.2*(S[i][j] + S[i][j-1] + S[i][j+1]
 *                           + S[i+1][j] + S[i-1][j]);
 *
 * Arguments: src / dst are the register names (without '%') holding the source
 * and destination base pointers.
 *
 * Registers:
 *   r14 = ps (row pitch in bytes), rbx = nvec, rbp = ntail
 *   rsi = rows left, rcx = byte offset of the current column inside the row,
 *   rdi = vector steps left in this row,
 *   r8  = &S[i-1][0], r9 = &S[i][0], r10 = &S[i+1][0], r11 = &D[i][0],
 *   rax = scratch.
 *
 * Written once as an assembler macro; expands inline (no call emitted).
 */
        .macro  jacobi_sweep src, dst

        /* number of interior rows = n-2 = 4*nvec + ntail                  */
        movq    %rbx, %rax
        shlq    $2, %rax
        addq    %rbp, %rax
        movq    %rax, %rsi

        movq    %\src, %r8              /* &S[0][0]                       */
        leaq    (%\src,%r14), %r9       /* &S[1][0]                       */
        leaq    (%\src,%r14,2), %r10    /* &S[2][0]                       */
        leaq    (%\dst,%r14), %r11      /* &D[1][0]                       */

        .p2align 4
1:                                      /* row loop                       */
        movq    $8, %rcx                /* offset of column 1             */
        movq    %rbx, %rdi
        testq   %rdi, %rdi
        jz      5f

        .p2align 4
2:                                      /* AVX loop: 4 columns per step   */
        vmovupd (%r8,%rcx), %ymm0       /* S[i-1][j .. j+3]               */
        vmovupd (%r9,%rcx), %ymm1       /* S[i  ][j .. j+3]               */
        vmovupd -8(%r9,%rcx), %ymm2     /* S[i  ][j-1 .. j+2]  (left)     */
        vmovupd 8(%r9,%rcx), %ymm3      /* S[i  ][j+1 .. j+4]  (right)    */
        vmovupd (%r10,%rcx), %ymm4      /* S[i+1][j .. j+3]               */
        vaddpd  %ymm2, %ymm1, %ymm5     /* c + l                          */
        vaddpd  %ymm3, %ymm5, %ymm5     /* + r                            */
        vaddpd  %ymm4, %ymm5, %ymm5     /* + down                         */
        vaddpd  %ymm0, %ymm5, %ymm5     /* + up                           */
        vmulpd  %ymm15, %ymm5, %ymm5    /* * 0.2                          */
        vmovupd %ymm5, (%r11,%rcx)      /* D[i][j .. j+3]                 */
        addq    $32, %rcx
        decq    %rdi
        jnz     2b

5:                                      /* 2-wide step if ntail >= 2      */
        cmpq    $2, %rbp
        jl      3f
        vmovupd (%r8,%rcx), %xmm0
        vmovupd (%r9,%rcx), %xmm1
        vmovupd -8(%r9,%rcx), %xmm2
        vmovupd 8(%r9,%rcx), %xmm3
        vmovupd (%r10,%rcx), %xmm4
        vaddpd  %xmm2, %xmm1, %xmm5
        vaddpd  %xmm3, %xmm5, %xmm5
        vaddpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm0, %xmm5, %xmm5
        vmulpd  %xmm14, %xmm5, %xmm5
        vmovupd %xmm5, (%r11,%rcx)
        addq    $16, %rcx

3:                                      /* scalar step if ntail is odd    */
        testq   $1, %rbp
        jz      4f
        vmovsd  (%r9,%rcx), %xmm1
        vmovsd  -8(%r9,%rcx), %xmm2
        vmovsd  8(%r9,%rcx), %xmm3
        vmovsd  (%r10,%rcx), %xmm4
        vmovsd  (%r8,%rcx), %xmm0
        vaddsd  %xmm2, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmulsd  %xmm13, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11,%rcx)

4:                                      /* next row: slide the pointers   */
        addq    %r14, %r8               /* S[i-1][0] -> S[i][0]           */
        addq    %r14, %r9               /* S[i  ][0] -> S[i+1][0]         */
        addq    %r14, %r10              /* S[i+1][0] -> S[i+2][0]         */
        addq    %r14, %r11              /* D[i  ][0] -> D[i+1][0]         */
        decq    %rsi
        jnz     1b
        .endm

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d,@function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12              /* r12 = A                       */
        movq    %rcx, %r13              /* r13 = B                       */

        /* guards (tsteps >= 1 and n >= 3 are promised, but be safe)        */
        testq   %rdi, %rdi
        jle     .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        leaq    (,%rsi,8), %r14         /* r14 = ps = 8*n (row pitch)     */
        movq    %rsi, %rax
        subq    $2, %rax                /* rax = W = n-2 (interior width) */
        movq    %rax, %rbx
        shrq    $2, %rbx                /* rbx = nvec = W / 4             */
        andq    $3, %rax                /* rax = ntail = W % 4            */
        movq    %rax, %rbp              /* rbp = ntail                    */
        movq    %rdi, %r15              /* r15 = tsteps loop counter      */

        /* 0.2 constants: ymm15 x4, xmm14 x2, xmm13 x1                     */
        vbroadcastsd .Lc02(%rip), %ymm15
        vmovupd      .Lc02x2(%rip), %xmm14
        vmovsd       .Lc02(%rip), %xmm13

        .p2align 4
.Ltloop:
        jacobi_sweep r12, r13           /* A -> B */
        jacobi_sweep r13, r12           /* B -> A */
        decq    %r15
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d,.-jacobi2d

        .section .rodata
        .align  8
.Lc02:
        .double 0.2
        .align  16
.Lc02x2:
        .double 0.2
        .double 0.2

        .section .note.GNU-stack,"",@progbits

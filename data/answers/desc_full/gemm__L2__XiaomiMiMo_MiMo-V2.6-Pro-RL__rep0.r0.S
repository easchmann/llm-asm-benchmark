/*
 * gemm : C = alpha * A * B + beta * C   (row-major, doubles)
 *
 *   A : ni x nk      B : nk x nj      C : ni x nj
 *
 * C[i*nj + j] = alpha * sum_{k=0..nk-1} A[i*nk+k]*B[k*nj+j] + beta*C[i*nj+j]
 *
 * Implementation notes:
 * - Columns of C are processed in bands of 32; the 32 elements of one output
 *   row are kept in 8 YMM accumulators and only written back once.
 * - Left-over columns (nj % 32) are handled with 4-wide vector chunks and,
 *   for the final 1..3 columns, with scalar code.
 * - Each output element is computed as
 *       s = 0; for (k) s += A(i,k)*B(k,j);
 *       C(i,j) = alpha*s + beta*C(i,j);
 *   i.e. exactly the accumulation order of a naive reference implementation,
 *   one rounding per multiply and one per add (no FMA is used).
 *   No loads/stores outside of the input/output arrays are performed.
 *
 * System V AMD64 ABI:
 *   rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $32, %rsp                 /* scratch: alpha, beta */

        /* keep alpha / beta in memory so we can broadcast from memory (AVX) */
        vmovsd  %xmm0, (%rsp)             /* alpha */
        vmovsd  %xmm1, 8(%rsp)            /* beta  */
        vbroadcastsd (%rsp),  %ymm8       /* alpha * (1,1,1,1) */
        vbroadcastsd 8(%rsp), %ymm9       /* beta  * (1,1,1,1) */

        /* persistent registers */
        movq    %rsi, %r12                /* nj                              */
        movq    %rdx, %r13                /* nk                              */
        movq    %rcx, %r15                /* C                               */
        movq    %r8,  %r14                /* A                               */
        movq    %rdi, %rbx                /* ni                              */
        /* r9  = B                                                         */

        xorq    %rax, %rax                /* j0 = 0                          */

        .p2align 4
.Lband:
        cmpq    %r12, %rax                /* j0 >= nj ?                      */
        jge     .Ldone

        movq    %r12, %r11
        subq    %rax, %r11                /* r11 = nj - j0                   */
        cmpq    $32, %r11
        jl      .Ltail                    /* remainder band                  */

        /* ---------- full band: columns [j0, j0+32) ---------- */
        leaq    (%r9,  %rax, 8), %r8      /* r8  = B + j0                    */
        leaq    (%r15, %rax, 8), %r10     /* r10 = C + j0   (row pointer)    */
        movq    %r14, %rsi                /* rsi = A        (row pointer)    */
        movq    %rbx, %rdi                /* rdi = remaining rows            */

        .p2align 4
.Lrow32:
        vxorpd  %ymm0, %ymm0, %ymm0       /* acc = 0  (only products)        */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r8,  %rdx                /* rdx = B(k=0, j0)                */
        movq    %r13, %rcx                /* rcx = k counter                 */

        .p2align 4
.Lk32:
        vbroadcastsd (%rsi), %ymm10       /* a = A(i,k)                      */

        vmovupd (%rdx),  %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0

        vmovupd 32(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1

        vmovupd 64(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2

        vmovupd 96(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        vmovupd 128(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4

        vmovupd 160(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5

        vmovupd 192(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        vmovupd 224(%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        addq    $8, %rsi                  /* A(i,k+1)                        */
        leaq    (%rdx,%r12,8), %rdx       /* B(k+1, j0)                      */
        decq    %rcx
        jnz     .Lk32

        /* C(i, j0..j0+32) = alpha * acc + beta * C(i, j0..j0+32)           */
        vmovupd (%r10), %ymm11
        vmulpd  %ymm8, %ymm0, %ymm0       /* alpha * s                       */
        vmulpd  %ymm9, %ymm11, %ymm11     /* beta  * C                       */
        vaddpd  %ymm11, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)

        vmovupd 32(%r10), %ymm11
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r10)

        vmovupd 64(%r10), %ymm11
        vmulpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd %ymm2, 64(%r10)

        vmovupd 96(%r10), %ymm11
        vmulpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd %ymm3, 96(%r10)

        vmovupd 128(%r10), %ymm11
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd %ymm4, 128(%r10)

        vmovupd 160(%r10), %ymm11
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vmovupd %ymm5, 160(%r10)

        vmovupd 192(%r10), %ymm11
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmovupd %ymm6, 192(%r10)

        vmovupd 224(%r10), %ymm11
        vmulpd  %ymm8, %ymm7, %ymm7
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        vmovupd %ymm7, 224(%r10)

        leaq    (%r10,%r12,8), %r10       /* next row of C                   */
        decq    %rdi
        jnz     .Lrow32

        addq    $32, %rax                 /* j0 += 32                        */
        jmp     .Lband

        /* ---------- remainder band: columns [j0, nj), < 32 wide ----------
           rax = j0                                                               */
.Ltail:
        leaq    (%r9,  %rax, 8), %r8      /* r8  = B + j0 (chunk base)       */
        leaq    (%r15, %rax, 8), %r11     /* r11 = C + j0 (row 0 of band)    */
        movq    %r12, %r9
        subq    %rax, %r9                 /* r9  = #columns left (1..31)     */

        .p2align 4
.Lchunk:
        cmpq    $4, %r9
        jl      .Lscalar_rest

        /* --- 4 column chunk, one YMM accumulator --- */
        movq    %r14, %rsi                /* A                               */
        movq    %r11, %r10                /* C row pointer of this chunk     */
        movq    %rbx, %rdi                /* rows                            */
        .p2align 4
.Lrow4:
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8,  %rdx                /* B chunk start                   */
        movq    %r13, %rcx                /* k counter                       */
        .p2align 4
.Lk4:
        vbroadcastsd (%rsi), %ymm10
        vmovupd (%rdx), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        addq    $8, %rsi
        leaq    (%rdx,%r12,8), %rdx
        decq    %rcx
        jnz     .Lk4

        vmovupd (%r10), %ymm11
        vmulpd  %ymm8, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)

        leaq    (%r10,%r12,8), %r10
        decq    %rdi
        jnz     .Lrow4

        addq    $32, %r8                  /* next 4 columns of B             */
        addq    $32, %r11                 /* next 4 columns of C             */
        subq    $4, %r9
        jmp     .Lchunk

        /* --- last 1..3 columns: scalar dot products --- */
.Lscalar_rest:
        testq   %r9, %r9
        jz      .Ldone

        .p2align 4
.Lscol:
        movq    %r14, %rsi                /* A                               */
        movq    %r11, %r10                /* C column, row 0                 */
        movq    %rbx, %rdi                /* rows                            */
        .p2align 4
.Lsrow:
        vxorpd  %xmm0, %xmm0, %xmm0       /* s = 0                           */
        movq    %r8,  %rdx                /* B(k=0, j)                       */
        movq    %r13, %rcx                /* k counter                       */
        .p2align 4
.Lsk:
        vmovsd  (%rsi), %xmm1             /* A(i,k)                          */
        vmovsd  (%rdx), %xmm2             /* B(k,j)                          */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        leaq    (%rdx,%r12,8), %rdx
        decq    %rcx
        jnz     .Lsk

        vmovsd  (%r10), %xmm2             /* C(i,j)                          */
        vmulsd  %xmm8, %xmm0, %xmm0       /* alpha * s                       */
        vmulsd  %xmm9, %xmm2, %xmm2       /* beta  * C                       */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)

        leaq    (%r10,%r12,8), %r10       /* next row of C                   */
        decq    %rdi
        jnz     .Lsrow

        addq    $8, %r8                   /* next column of B                */
        addq    $8, %r11                  /* next column of C                */
        decq    %r9
        jnz     .Lscol

.Ldone:
        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits

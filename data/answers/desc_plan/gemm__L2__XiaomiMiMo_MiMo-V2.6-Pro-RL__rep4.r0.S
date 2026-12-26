/* ---------------------------------------------------------------- */
/*  gemm : C = alpha * A * B + beta * C                              */
/*                                                                  */
/*  void gemm(long ni, long nj, long nk, double alpha, double beta,  */
/*            double *C, const double *A, const double *B);          */
/*                                                                  */
/*  row-major, double precision, x86-64 System V, GNU assembler      */
/* ---------------------------------------------------------------- */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------------------------------------------------- */
        /* move arguments into the long-living registers         */
        /*   r12 = ni, r13 = nj, r14 = nk                        */
        /*   rsi = C,  rbx = A,  rdi = B                         */
        /* ---------------------------------------------------- */
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %rsi
        movq    %r8,  %rbx
        movq    %r9,  %rdi

        leaq    (,%r13,8), %rbp         /* rbp = 8*nj : stride of B and C rows */
        leaq    (,%r14,8), %r15         /* r15 = 8*nk : stride of A rows       */
        movq    %r13, %rax
        andq    $-4, %rax               /* nj & ~3                             */
        leaq    (,%rax,8), %r13         /* r13 = byte end of 4-wide column part*/

        /* alpha -> ymm0 (4 lanes), beta -> ymm1 (4 lanes) */
        subq    $24, %rsp
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm0
        vbroadcastsd 8(%rsp), %ymm1
        addq    $24, %rsp

        /* ---------------------------------------------------- */
        /* row-group loop : 2 rows of C (1 row for the tail)     */
        /* ---------------------------------------------------- */
.Lrows:
        testq   %r12, %r12
        jz      .Ldone

        leaq    (%rbx,%r15), %r10       /* &A[r+1][0] */
        leaq    (%rsi,%rbp), %r11       /* &C[r+1][0] */
        cmpq    $2, %r12
        jge     .Lgroup_ok
        movq    %rbx, %r10              /* single row: alias A[r+1] to A[r] */
        movq    %rsi, %r11
.Lgroup_ok:
        xorq    %rax, %rax              /* column block offset j*8 */

        /* ---------------------------------------------------- */
        /* column blocks of 4 doubles of B and C                 */
        /* ---------------------------------------------------- */
.Lcols:
        cmpq    %r13, %rax
        jge     .Ltail

        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulators, +0.0 */
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r14, %rcx              /* nk */
        movq    %rbx, %r8               /* &A[r][0]   */
        movq    %r10, %r9               /* &A[r+1][0] */
        leaq    (%rdi,%rax), %rdx       /* &B[0][j]   */

        /* k = 0 .. nk-1, strict order */
.Lk:
        vbroadcastsd (%r8), %ymm4       /* A[r,k]   */
        vbroadcastsd (%r9), %ymm5       /* A[r+1,k] */
        vmovupd (%rdx), %ymm6           /* B[k,j..j+3] */
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %r8
        addq    $8, %r9
        addq    %rbp, %rdx              /* next B row */
        decq    %rcx
        jnz     .Lk

        /* C = alpha*S + beta*C */
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3

        vmovupd (%rsi,%rax), %ymm7
        vmulpd  %ymm1, %ymm7, %ymm7
        vaddpd  %ymm2, %ymm7, %ymm7
        vmovupd %ymm7, (%rsi,%rax)

        cmpq    $2, %r12
        jl      .Lcols_next
        vmovupd (%r11,%rax), %ymm7
        vmulpd  %ymm1, %ymm7, %ymm7
        vaddpd  %ymm3, %ymm7, %ymm7
        vmovupd %ymm7, (%r11,%rax)

.Lcols_next:
        addq    $32, %rax
        jmp     .Lcols

        /* ---------------------------------------------------- */
        /* scalar tail : the nj & 3 remaining columns            */
        /* ---------------------------------------------------- */
.Ltail:
        movq    %r13, %rax              /* first tail column offset j*8 */
.Ltail_cols:
        cmpq    %rbp, %rax
        jge     .Ladvance

        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %r14, %rcx
        movq    %rbx, %r8
        movq    %r10, %r9
        leaq    (%rdi,%rax), %rdx

.Ltail_k:
        vmovsd  (%r8), %xmm4            /* A[r,k]   */
        vmovsd  (%r9), %xmm5            /* A[r+1,k] */
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $8, %r8
        addq    $8, %r9
        addq    %rbp, %rdx
        decq    %rcx
        jnz     .Ltail_k

        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * S   */
        vmovsd  (%rsi,%rax), %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7     /* beta * C    */
        vaddsd  %xmm2, %xmm7, %xmm7
        vmovsd  %xmm7, (%rsi,%rax)

        cmpq    $2, %r12
        jl      .Ltail_next
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  (%r11,%rax), %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7
        vaddsd  %xmm3, %xmm7, %xmm7
        vmovsd  %xmm7, (%r11,%rax)

.Ltail_next:
        addq    $8, %rax
        jmp     .Ltail_cols

        /* ---------------------------------------------------- */
        /* next row group                                        */
        /* ---------------------------------------------------- */
.Ladvance:
        cmpq    $2, %r12
        jl      .Lrow_one
        leaq    (%rbx,%r15,2), %rbx
        leaq    (%rsi,%rbp,2), %rsi
        subq    $2, %r12
        jmp     .Lrows
.Lrow_one:
        addq    %r15, %rbx
        addq    %rbp, %rsi
        decq    %r12
        jmp     .Lrows

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits

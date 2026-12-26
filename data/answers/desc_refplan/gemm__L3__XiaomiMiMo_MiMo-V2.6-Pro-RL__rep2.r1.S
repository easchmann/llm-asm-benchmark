/*  gemm(long ni, long nj, long nk,
 *       double alpha, double beta,
 *       double *C, const double *A, const double *B)
 *
 *      C = beta * C + alpha * A * B
 *
 *  A : ni x nk,  B : nk x nj,  C : ni x nj, all row-major,
 *  element (i,j) of a matrix with c columns lives at index i*c + j.
 *
 *  Registers
 *      rdi   rows of C still to do
 *      rsi   8*nj  (byte stride of one row of C and of one row of B)
 *      rdx   nk
 *      rcx   current row of C
 *      r8    current row of A
 *      r9    base of B
 *      r10   k
 *      r11   current row k of B
 *      rax   byte offset of the current column inside the row
 *      rbx   (8*nj) & -32  -> byte length of the part of a row that is
 *            a multiple of four doubles (0 if nj < 4)
 *      xmm0  alpha, xmm1 beta, ymm5 = beta in all four lanes
 *      ymm2  alpha*A[i][k] in all four lanes, ymm3 scratch
 *
 *  Note on VEX operand order (AT&T): the memory operand of a 3-operand
 *  AVX instruction goes in the FIRST position, e.g.
 *      vmulsd mem, %xmm0, %xmm2     =  Intel vmulsd xmm2, xmm0, mem
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx

        shlq    $3, %rsi                      /* rsi = 8*nj (row stride) */
        movq    %rsi, %rbx
        andq    $-32, %rbx                    /* 4-wide part of a row    */
        vbroadcastsd %xmm1, %ymm5             /* ymm5 = (beta,beta,beta,beta) */

        /* ---------------- one row i of C/A ---------------- */
.Lrow:
        /* ----- C[i][:] *= beta ----- */
        xorl    %eax, %eax
        testq   %rbx, %rbx
        jz      .Lbeta_scal
.Lbeta_vec:
        vmovupd (%rcx,%rax), %ymm3
        vmulpd  %ymm3, %ymm5, %ymm3
        vmovupd %ymm3, (%rcx,%rax)
        addq    $32, %rax
        cmpq    %rbx, %rax
        jb      .Lbeta_vec

.Lbeta_scal:
        cmpq    %rsi, %rax
        jae     .Lbeta_done
.Lbeta_s1:
        vmulsd  (%rcx,%rax), %xmm1, %xmm3
        vmovsd  %xmm3, (%rcx,%rax)
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .Lbeta_s1
.Lbeta_done:

        /* ----- C[i][:] += alpha * sum_k A[i][k] * B[k][:] ----- */
        movq    %r9, %r11                     /* -> row 0 of B          */
        xorl    %r10d, %r10d                  /* k = 0                  */
.Lkloop:
        vmulsd  (%r8,%r10,8), %xmm0, %xmm2    /* s = alpha * A[i][k]    */
        vbroadcastsd %xmm2, %ymm2             /* ymm2 = (s,s,s,s)       */

        xorl    %eax, %eax
        testq   %rbx, %rbx
        jz      .Lacc_scal
.Lacc_vec:
        vmovupd (%r11,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  (%rcx,%rax), %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%rax)
        addq    $32, %rax
        cmpq    %rbx, %rax
        jb      .Lacc_vec

.Lacc_scal:
        cmpq    %rsi, %rax
        jae     .Lknext
.Lacc_s1:
        vmulsd  (%r11,%rax), %xmm2, %xmm3     /* xmm2 lane 0 == s       */
        vaddsd  (%rcx,%rax), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax)
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .Lacc_s1

.Lknext:
        addq    %rsi, %r11                    /* -> next row of B       */
        incq    %r10                          /* ++k                    */
        cmpq    %rdx, %r10
        jb      .Lkloop

        leaq    (%r8,%rdx,8), %r8             /* -> next row of A       */
        addq    %rsi, %rcx                    /* -> next row of C       */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits

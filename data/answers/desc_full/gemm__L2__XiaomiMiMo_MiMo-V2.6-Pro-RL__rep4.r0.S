/*
 *  gemm
 *
 *      void gemm(long ni, long nj, long nk,
 *                double alpha, double beta,
 *                double *C, const double *A, const double *B);
 *
 *      computes  C = alpha * A * B + beta * C
 *
 *      A : ni x nk,  B : nk x nj,  C : ni x nj,  all stored row-major
 *      (element (i,j) of a matrix with c columns is at index i*c + j)
 *      C is read and written; the arrays do not overlap.
 *      ni, nj, nk >= 1.
 *
 *      System V AMD64 ABI:
 *          rdi = ni, rsi = nj, rdx = nk
 *          xmm0 = alpha, xmm1  = beta
 *          rcx = C, r8 = A, r9 = B
 *
 *      Strategy: rows of C are traversed in the outer loop.  Columns of the
 *      current row are processed in blocks of 16 / 8 / 4 / 2 / 1 columns, the
 *      block accumulators live in registers while the inner k-loop multiplies
 *      the row of A with the corresponding block of rows of B.  Only AVX/AVX2
 *      instructions (no FMA, no AVX-512) and no calls are used, so the results
 *      are identical to a straightforward C implementation with the k-sum
 *      accumulated in increasing k order.
 */

        .text

/* ---------------------------------------------------------------------
 *  GEMM_JBLOCK W, TAG
 *
 *  Process one block of W consecutive columns (W = 16, 8, 4, 2 or 1).
 *
 *  In : rax = byte offset of the block inside a row (j*8)
 *       r8  = A row pointer  (A + i*nk*8)
 *       r9  = B base pointer
 *       rcx = C row pointer  (C + i*nj*8)
 *       r13 = nk,  r15 = 8*nj
 *       xmm/ymm 14 = alpha broadcast, xmm/ymm 13 = beta broadcast
 *  Out: r10, r11, rdx, rsi and ymm0..ymm8 scratch;
 *       rax, r8, rcx, r9, r12..r15 preserved
 * ------------------------------------------------------------------- */
        .macro  GEMM_JBLOCK W, TAG

        mov     %r8,  %r10              /* r10 -> A[i][*]               */
        lea     (%r9,%rax),  %r11       /* r11 -> B[*][j]               */
        lea     (%rcx,%rax), %rsi       /* rsi -> C[i][j]               */

        /* ---- accumulators : sum_k A[i][k] * B[k][j .. j+W-1] ---- */
        .if \W == 16
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        .endif
        .if \W == 8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        .endif
        .if \W == 4
        vxorpd  %ymm0, %ymm0, %ymm0
        .endif
        .if \W == 2
        vxorpd  %xmm0, %xmm0, %xmm0
        .endif
        .if \W == 1
        vxorpd  %xmm0, %xmm0, %xmm0
        .endif

        xor     %rdx, %rdx              /* k = 0                        */
.Lk_\TAG:
        .if \W == 16
        vbroadcastsd (%r10), %ymm4
        vmulpd  0(%r11),   %ymm4, %ymm5
        vmulpd  32(%r11),  %ymm4, %ymm6
        vmulpd  64(%r11),  %ymm4, %ymm7
        vmulpd  96(%r11),  %ymm4, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        .endif
        .if \W == 8
        vbroadcastsd (%r10), %ymm4
        vmulpd  0(%r11),   %ymm4, %ymm5
        vmulpd  32(%r11),  %ymm4, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        .endif
        .if \W == 4
        vbroadcastsd (%r10), %ymm4
        vmulpd  0(%r11),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        .endif
        .if \W == 2
        vbroadcastsd (%r10), %ymm4
        vmulpd  0(%r11),  %xmm4, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        .endif
        .if \W == 1
        vmovsd  (%r10), %xmm4
        vmulsd  0(%r11), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        .endif

        add     $8,  %r10               /* next k in the row of A       */
        add     %r15, %r11              /* next k in B                  */
        inc     %rdx
        cmp     %r13, %rdx
        jb      .Lk_\TAG

        /* ---- C[i][j..] = alpha * acc + beta * C[i][j..] ---- */
        .if \W == 16
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vmulpd  %ymm13, 0(%rsi),   %ymm5
        vmulpd  %ymm13, 32(%rsi),  %ymm6
        vmulpd  %ymm13, 64(%rsi),  %ymm7
        vmulpd  %ymm13, 96(%rsi),  %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm0, 0(%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        .endif
        .if \W == 8
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm13, 0(%rsi),  %ymm5
        vmulpd  %ymm13, 32(%rsi), %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm0, 0(%rsi)
        vmovupd %ymm1, 32(%rsi)
        .endif
        .if \W == 4
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm13, 0(%rsi), %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rsi)
        .endif
        .if \W == 2
        vmulpd  %xmm14, %xmm0, %xmm0
        vmulpd  %xmm13, 0(%rsi), %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vmovupd %xmm0, 0(%rsi)
        .endif
        .if \W == 1
        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm13, (%rsi), %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        .endif

        .endm

/* ==================================================================== */
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        and     $-32, %rsp

        vbroadcastsd %xmm0, %ymm14              /* alpha in all lanes   */
        vbroadcastsd %xmm1, %ymm13              /* beta  in all lanes   */

        mov     %rdi, %rbx                      /* rbx  = ni            */
        mov     %rsi, %r15
        shl     $3, %r15                        /* r15  = 8*nj  (stride)*/
        mov     %rsi, %rdi
        and     $-16, %rdi
        shl     $3, %rdi
        mov     %rdi, %r12                      /* r12  = 8*(nj & ~15)  */
        mov     %rdx, %r13                      /* r13  = nk            */
        mov     %rdx, %r14
        shl     $3, %r14                        /* r14  = 8*nk (A stride)*/

        /* rcx = C row pointer, r8 = A row pointer, r9 = B base */

.Lrow:
        xor     %rax, %rax                      /* byte offset in row   */

        /* ---- blocks of 16 columns ---- */
.Lcol16:
        cmp     %r12, %rax
        jae     .Lcol8
        GEMM_JBLOCK 16, m
        add     $128, %rax
        jmp     .Lcol16

        /* ---- remaining columns: 8 / 4 / 2 / 1 wide blocks ---- */
.Lcol8:
        mov     %r15, %rdx
        sub     %rax, %rdx
        cmp     $64, %rdx
        jb      .Lcol4
        GEMM_JBLOCK 8, s8
        add     $64, %rax
        jmp     .Lcol8
.Lcol4:
        mov     %r15, %rdx
        sub     %rax, %rdx
        cmp     $32, %rdx
        jb      .Lcol2
        GEMM_JBLOCK 4, s4
        add     $32, %rax
        jmp     .Lcol4
.Lcol2:
        mov     %r15, %rdx
        sub     %rax, %rdx
        cmp     $16, %rdx
        jb      .Lcol1
        GEMM_JBLOCK 2, s2
        add     $16, %rax
        jmp     .Lcol2
.Lcol1:
        mov     %r15, %rdx
        sub     %rax, %rdx
        cmp     $8, %rdx
        jb      .Lrow_next
        GEMM_JBLOCK 1, s1
        add     $8, %rax
        jmp     .Lcol1

.Lrow_next:
        add     %r14, %r8                       /* next row of A        */
        add     %r15, %rcx                      /* next row of C        */
        dec     %rbx
        jnz     .Lrow

        vzeroupper
        lea     -40(%rbp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits

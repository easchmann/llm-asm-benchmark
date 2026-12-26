/*
 * gemm:  C = alpha * A * B + beta * C
 *
 *   A : ni x nk   B : nk x nj   C : ni x nj   (all row-major)
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * SysV AMD64 arguments:
 *   ni=rdi  nj=rsi  nk=rdx  alpha=xmm0  beta=xmm1  C=rcx  A=r8  B=r9
 *
 * Registers used:
 *   rdi  : rows of C still to do
 *   rsi  : nj
 *   rdx  : nk
 *   rcx  : pointer to current row of C
 *   r8   : pointer to current row of A
 *   r9   : base of B (never changed)
 *   r10  : pointer to row k of B
 *   r11  : k
 *   rax  : column index j
 *   rbx  : nj & ~3  (end of the vector part, callee saved)
 *   xmm0 : alpha,  xmm1 : beta  (kept for the scalar parts)
 *   xmm6 : s = alpha * A[i][k]
 *   ymm2 : broadcast of s,  ymm5 : broadcast of beta
 *   ymm3, ymm4 : temporaries
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        push    %rbx

        mov     %rsi, %rbx
        and     $-4, %rbx                  /* rbx = 4 * (nj / 4) */
        vbroadcastsd %xmm1, %ymm5          /* ymm5 = beta        */

        test    %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ---------- C[i][*] *= beta ---------- */
        xor     %rax, %rax
        cmp     %rbx, %rax
        jae     .Lbeta_scalar
        .p2align 4
.Lbeta_vec:
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm5, %ymm3, %ymm3        /* ymm3 = C * beta  */
        vmovupd %ymm3, (%rcx,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lbeta_vec

.Lbeta_scalar:
        mov     %rbx, %rax
        cmp     %rsi, %rax
        jae     .Lk_init
        .p2align 4
.Lbeta_scal:
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jb      .Lbeta_scal

        /* ---------- C[i][*] += sum_k s * B[k][*] ---------- */
        .p2align 4
.Lk_init:
        mov     %r9, %r10                  /* r10 -> B row 0   */
        xor     %r11, %r11                 /* k = 0            */
        .p2align 4
.Lk:
        cmp     %rdx, %r11
        jae     .Lk_done

        vmovsd  (%r8,%r11,8), %xmm6        /* A[i][k]          */
        vmulsd  %xmm0, %xmm6, %xmm6        /* s = alpha * A[i][k] */
        vbroadcastsd %xmm6, %ymm2

        xor     %rax, %rax
        cmp     %rbx, %rax
        jae     .Lk_scalar
        .p2align 4
.Lk_vec:
        vmovupd (%r10,%rax,8), %ymm3             /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3              /* * s          */
        vaddpd  (%rcx,%rax,8), %ymm3, %ymm3      /* + C[i][..]   */
        vmovupd %ymm3, (%rcx,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lk_vec

.Lk_scalar:
        mov     %rbx, %rax
        cmp     %rsi, %rax
        jae     .Lk_next
        .p2align 4
.Lk_scal:
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  %xmm6, %xmm3, %xmm3
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jb      .Lk_scal

.Lk_next:
        lea     (%r10,%rsi,8), %r10        /* next row of B    */
        inc     %r11
        jmp     .Lk

        /* ---------- next row of C and of A ---------- */
        .p2align 4
.Lk_done:
        lea     (%rcx,%rsi,8), %rcx        /* C row  += 8*nj   */
        lea     (%r8,%rdx,8), %r8          /* A row  += 8*nk   */
        dec     %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits

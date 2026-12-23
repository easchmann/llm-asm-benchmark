# =============================================================================
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Row-major matrices: A is ni x nk, B is nk x nj, C is ni x nj (in/out).
# For every row i of C, evaluated in exactly the reference order:
#     C[i][j]   *= beta
#     for k = 0..nk-1:
#         C[i][j] += alpha * A[i][k] * B[k][j]
#
# System V x86-64 arguments:
#   ni -> %rdi    nj -> %rsi    nk -> %rdx    C -> %rcx    A -> %r8    B -> %r9
#   alpha -> %xmm0    beta -> %xmm1
#
# The j loop is vectorized with AVX (4 doubles per iteration using vmulpd /
# vaddpd, i.e. exactly the same IEEE rounding as the scalar operations);
# the last nj % 4 elements are processed one at a time, so no element outside
# the current row is ever touched.  Only Ssse2/AVX instructions are used.
# =============================================================================

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        push    %rbx
        push    %r14
        push    %r15
        sub     $16, %rsp            # scratch: (%rsp) = t, 8(%rsp) = beta

        mov     %rsi, %r10           # r10 = nj
        mov     %rdx, %r11           # r11 = nk
        mov     %r9,  %rbx           # rbx = B base pointer
        mov     %rcx, %r14           # r14 = current row of C
        mov     %r8,  %r15           # r15 = current element of A (walks rows)
        vmovapd %xmm0, %xmm2         # xmm2 = alpha
        vmovapd %xmm1, %xmm3         # xmm3 = beta
        vmovsd  %xmm3, 8(%rsp)
        vbroadcastsd 8(%rsp), %ymm4  # ymm4 = {beta, beta, beta, beta}

.Li_loop:                            # ---------------- row i ----------------
        # ---------- C[i][j] *= beta ----------
        mov     %r14, %rcx           # rcx = &C[i][0]
        mov     %r10, %rax           # rax = elements remaining
.Lbeta_vec:
        cmp     $4, %rax
        jb      .Lbeta_tail
        vmulpd  (%rcx), %ymm4, %ymm0 # beta * C[i][j..j+3]
        vmovupd %ymm0, (%rcx)
        add     $32, %rcx
        sub     $4, %rax
        jmp     .Lbeta_vec
.Lbeta_tail:
        test    %rax, %rax
        je      .Lbeta_done
.Lbeta_scalar:
        vmulsd  (%rcx), %xmm3, %xmm0 # beta * C[i][j]
        vmovsd  %xmm0, (%rcx)
        add     $8, %rcx
        dec     %rax
        jnz     .Lbeta_scalar
.Lbeta_done:

        # ---------- for k: C[i][j] += alpha*A[i][k] * B[k][j] ----------
        xor     %edx, %edx           # k = 0
        mov     %rbx, %r8            # r8 = &B[k][0]
.Lk_loop:
        vmulsd  (%r15), %xmm2, %xmm0 # t = alpha * A[i][k]
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm5   # ymm5 = {t, t, t, t}
        mov     %r14, %rcx           # rcx = &C[i][0]
        mov     %r8,  %r9            # r9  = &B[k][0]
        mov     %r10, %rax           # rax = elements remaining
.Lacc_vec:
        cmp     $4, %rax
        jb      .Lacc_tail
        vmulpd  (%r9), %ymm5, %ymm1  # p = t * B[k][j..j+3]
        vaddpd  (%rcx), %ymm1, %ymm0 # s = C[i][j..j+3] + p
        vmovupd %ymm0, (%rcx)
        add     $32, %rcx
        add     $32, %r9
        sub     $4, %rax
        jmp     .Lacc_vec
.Lacc_tail:
        test    %rax, %rax
        je      .Lacc_done
.Lacc_scalar:
        vmulsd  (%r9), %xmm5, %xmm1  # p = t * B[k][j]
        vaddsd  (%rcx), %xmm1, %xmm0 # s = C[i][j] + p
        vmovsd  %xmm0, (%rcx)
        add     $8, %rcx
        add     $8, %r9
        dec     %rax
        jnz     .Lacc_scalar
.Lacc_done:
        lea     (%r8,%r10,8), %r8    # advance to next row of B
        add     $8, %r15             # next element within row i of A
        inc     %rdx
        cmp     %r11, %rdx
        jb      .Lk_loop

        lea     (%r14,%r10,8), %r14  # advance to next row of C
        dec     %rdi
        jnz     .Li_loop

        vzeroupper
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits

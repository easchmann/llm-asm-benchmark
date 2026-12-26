# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#     B := alpha * A^T * B
#
# A is m x m unit lower triangular (row-major).  Only the strictly lower
# part A[k][i] with k > i is ever read; the diagonal counts as 1 and all
# other entries are ignored.  B is m x n (row-major) and is overwritten.
#
# System V AMD64 (Linux):   rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B
#
# Derivation of the algorithm
# ---------------------------
# A^T is unit upper triangular, hence
#     B_new[i][:] = alpha * ( B_old[i][:] + sum_{k>i} A[k][i] * B_old[k][:] )
# (the "1" comes from the unit diagonal, A[k][i] are the strictly-lower
# entries read "column-wise" as row i of A^T).
#
# Sweep the update index k in *increasing* order and apply, at each step k,
#
#     row_i += A[k][i] * row_k        for i = 0 .. k-1        (in place)
#
# This is safe: when step k runs, row k still holds its original values
# (row k is only ever written by steps k' > k, which have not run yet),
# and every destination row i < k has already served its turn as a source
# at step i.  Afterwards the whole m*n matrix B is multiplied by alpha.
#
# The inner loop streams over the contiguous columns of both rows with
# AVX (4 doubles per ymm, unrolled to 8), remainders handled in scalar.
# Only AVX/SSE2-class instructions are used (no FMA3, no AVX-512).
# ---------------------------------------------------------------------------

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 5
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15              # r15 = m
        mov     %rsi, %r14              # r14 = n
        mov     %rsi, %rbp
        shl     $3, %rbp                # rbp = 8*n (row stride of B in bytes)
        mov     %rdx, %r12              # r12 = A
        mov     %rcx, %r13              # r13 = B

        # ymm15 = alpha in all four lanes
        vmovddup        %xmm0, %xmm15
        vinsertf128     $1, %xmm15, %ymm15, %ymm15

        xor     %r8d, %r8d              # r8 = k = 0
.Lk_loop:
        cmp     %r15, %r8
        jge     .Lk_done

        # r11 = &B[k][0] = B + k*(8n)
        mov     %r8, %rax
        imul    %rbp, %rax
        lea     (%r13,%rax), %r11
        # r10 = &A[k][0] = A + k*m doubles; A[k][0..k-1] are the coefficients
        mov     %r8, %rax
        imul    %r15, %rax
        lea     (%r12,%rax,8), %r10

        # step k performs k updates: i = 0 .. k-1
        mov     %r8, %rcx
        test    %rcx, %rcx
        jz      .Lk_next
        mov     %r13, %rdx              # rdx = &B[i][0], starting at i = 0

.Li_loop:
        vbroadcastsd    (%r10), %ymm14  # ymm14 = A[k][i]
        mov     %r11, %r9               # r9 = moving pointer over source row k
        mov     %r14, %rsi
        shr     $3, %rsi                # number of full 8-column groups
        jz      .Lj_4
.Lj_8:                                  # ---- 8 columns per iteration ----
        vmovupd (%rdx), %ymm0
        vmovupd 32(%rdx), %ymm3
        vmulpd  (%r9), %ymm14, %ymm1    # coef * row_k[j .. j+3]
        vmulpd  32(%r9), %ymm14, %ymm2  # coef * row_k[j+4 .. j+7]
        vaddpd  %ymm1, %ymm0, %ymm0     # row_i += ...
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        add     $64, %rdx
        add     $64, %r9
        dec     %rsi
        jnz     .Lj_8
.Lj_4:                                  # ---- one leftover 4-column group ----
        test    $4, %r14
        jz      .Lj_1
        vmovupd (%rdx), %xmm0
        vmulpd  (%r9), %xmm14, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%rdx)
        add     $32, %rdx
        add     $32, %r9
.Lj_1:                                  # ---- 1..3 remaining columns ----
        mov     %r14, %rsi
        and     $3, %rsi
        jz      .Lj_end
.Lj_s:
        vmovsd  (%rdx), %xmm0
        vmulsd  (%r9), %xmm14, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        add     $8, %rdx
        add     $8, %r9
        dec     %rsi
        jnz     .Lj_s
.Lj_end:
        add     $8, %r10                # advance coefficient pointer to A[k][i+1]
        dec     %rcx
        jnz     .Li_loop

.Lk_next:
        inc     %r8
        jmp     .Lk_loop

.Lk_done:
        # ---- multiply every element of B by alpha (m*n elements) ----
        mov     %r15, %rbx
        imul    %r14, %rbx              # rbx = m*n
        mov     %r13, %rdx
        mov     %rbx, %rsi
        shr     $3, %rsi
        jz      .Ls_4
.Ls_8:                                  # ---- 8 elements per iteration ----
        vmovupd (%rdx), %ymm0
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        add     $64, %rdx
        dec     %rsi
        jnz     .Ls_8
.Ls_4:                                  # ---- one leftover 4-element group ----
        test    $4, %rbx
        jz      .Ls_1
        vmovupd (%rdx), %xmm0
        vmulpd  %xmm15, %xmm0, %xmm0
        vmovupd %xmm0, (%rdx)
        add     $16, %rdx
.Ls_1:                                  # ---- 1..3 remaining elements ----
        mov     %rbx, %rsi
        and     $3, %rsi
        jz      .Ls_end
.Ls_s:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        add     $8, %rdx
        dec     %rsi
        jnz     .Ls_s
.Ls_end:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits

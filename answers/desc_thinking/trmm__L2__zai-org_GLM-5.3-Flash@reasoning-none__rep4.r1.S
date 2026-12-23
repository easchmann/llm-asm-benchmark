# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#     B := alpha * A^T * B
#
# A is m x m unit lower triangular, row-major: only A[k][i] with k > i is
# ever read (the unit diagonal contributes the "1"); all other entries of A
# are ignored.  B is m x n, row-major, overwritten with the result.
#
# System V AMD64 (Linux):  rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B
#
# Math: A^T is unit upper triangular, hence
#     B_new[i][:] = alpha * ( B_old[i][:] + sum_{k>i} A[k][i] * B_old[k][:] ).
#
# Algorithm: sweep the update index k = 0 .. m-1 in increasing order and at
# each step do, in place,   row_i += A[k][i] * row_k   for i = 0 .. k-1.
# This is exact: when step k runs, row k has not been written yet (only
# steps k' > k write row k), so every source row is the original B_old[k],
# and every destination row i already holds the partial sum for i itself.
# Afterwards every element of B is multiplied by alpha.
#
# Robustness notes: the destination row base (&B[i][0]), the source row base
# (&B[k][0]) and the coefficient address (&A[k][i]) are all recomputed from
# the loop counters on every iteration, so no pointer can ever drift.  The
# walking pointers are reloaded from those exact bases each time.  Columns
# are covered as 8-wide (ymm), 4-wide (xmm) and 1..3 scalar groups; for any
# n this decomposition sums to exactly n columns (and m*n for the final
# alpha pass).  Only AVX (128/256-bit VEX, no FMA3, no AVX-512) is used.
# ---------------------------------------------------------------------------

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # r12 = m
        mov     %rsi, %r13              # r13 = n
        mov     %rsi, %rbx
        shl     $3, %rbx                # rbx = 8*n  (B row stride in bytes)
        mov     %rdx, %r14              # r14 = A
        mov     %rcx, %r15              # r15 = B

        # ymm15 = alpha replicated in all four lanes
        vmovddup        %xmm0, %xmm15
        vinsertf128     $1, %xmm15, %ymm15, %ymm15

        # ---------------- sweep:  row_i += A[k][i] * row_k  (i < k) ------
        xor     %r8d, %r8d              # r8 = k = 0
.Lk_loop:
        cmp     %r12, %r8
        jge     .Lsweep_done

        mov     %r8, %rax               # r10 = &B[k][0]  (source row base)
        imul    %rbx, %rax
        lea     (%r15,%rax), %r10

        mov     %r8, %rax               # r11 = &A[k][0]  (coefficient base)
        imul    %r12, %rax
        lea     (%r14,%rax,8), %r11

        xor     %r9d, %r9d              # r9 = i = 0
.Li_loop:
        cmp     %r8, %r9                # while (i < k)
        jge     .Li_done

        vmovddup        (%r11), %xmm13  # xmm13 = coefficient A[k][i] twice
        vinsertf128     $1, %xmm13, %ymm13, %ymm13   # ymm13 = A[k][i] x4
        add     $8, %r11                # next coefficient is A[k][i+1]

        mov     %r9, %rax               # rdx = &B[i][0]  (destination base)
        imul    %rbx, %rax
        lea     (%r15,%rax), %rdx

        mov     %rdx, %rdi              # rdi walks destination row i
        mov     %r10, %rsi              # rsi walks source row k

        mov     %r13, %rcx
        shr     $3, %rcx                # number of full 8-column blocks
        jz      .Lrem4
.Lup8:                                  # ---- 8 columns per iteration ----
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm2
        vmulpd  (%rsi), %ymm13, %ymm1   # coef * row_k[j .. j+3]
        vmulpd  32(%rsi), %ymm13, %ymm3 # coef * row_k[j+4 .. j+7]
        vaddpd  %ymm1, %ymm0, %ymm0     # row_i[j ..] += ...
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm2, 32(%rdi)
        add     $64, %rdi
        add     $64, %rsi
        dec     %rcx
        jnz     .Lup8
.Lrem4:                                 # ---- one leftover 4-column block ----
        test    $4, %r13
        jz      .Lrems
        vmovupd (%rdi), %xmm0
        vmulpd  (%rsi), %xmm13, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
.Lrems:                                 # ---- remaining 0..3 columns ----
        mov     %r13, %rcx
        and     $3, %rcx
        jz      .Li_next
.Lup1:
        vmovsd  (%rdi), %xmm0
        vmulsd  (%rsi), %xmm13, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lup1
.Li_next:
        inc     %r9
        jmp     .Li_loop
.Li_done:
        inc     %r8
        jmp     .Lk_loop

        # ---------------- scale the whole matrix by alpha ----------------
.Lsweep_done:
        mov     %r12, %rax
        imul    %r13, %rax              # rax = m*n
        mov     %r15, %rdx
        mov     %rax, %rcx
        shr     $3, %rcx                # number of full 8-element blocks
        jz      .Lsc4
.Lsc8:                                  # ---- 8 elements per iteration ----
        vmovupd (%rdx), %ymm0
        vmovupd 32(%rdx), %ymm2
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm2, 32(%rdx)
        add     $64, %rdx
        dec     %rcx
        jnz     .Lsc8
.Lsc4:                                  # ---- one leftover 4-element block ----
        test    $4, %rax
        jz      .Lscl_pre
        vmovupd (%rdx), %xmm0
        vmulpd  %xmm15, %xmm0, %xmm0
        vmovupd %xmm0, (%rdx)
        add     $16, %rdx
.Lscl_pre:                              # ---- remaining 1..3 elements ----
        mov     %rax, %rcx
        and     $3, %rcx
        jz      .Ldone
.Lscl:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        add     $8, %rdx
        dec     %rcx
        jnz     .Lscl
.Ldone:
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

# ============================================================================
# mm2.S -- D = alpha * A * B * C + beta * D
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch),
# all row-major with runtime dimensions (all sizes >= 1).
#
# Strategy:
#   pass 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   pass 2: D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# Both passes vectorize the contiguous dimension with 4-wide AVX (ymm)
# operations; remainders use 1-ymm chunks and scalar code. Every vector
# memory access uses an unaligned form, so no alignment is assumed.
# Only AVX1 instructions are used (no AVX2, no AVX-512, no FMA3,
# no calls). Assemble with: gcc -c mm2.S
# ============================================================================

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        push    %rbp                    # save callee-saved registers
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $40, %rsp               # locals:  (%rsp) = nk, 8(%rsp) = nl
                                        # stack args after prologue:
                                        #   96(%rsp) = B, 104(%rsp) = C,
                                        #   112(%rsp) = D

        mov     %rdi, %r14              # r14 = ni
        mov     %rsi, %r15              # r15 = nj
        mov     %rdx, (%rsp)            # save nk
        mov     %rcx, 8(%rsp)           # save nl
        mov     %r9,  %rbx              # rbx = A
        mov     96(%rsp), %r12          # r12 = B
        mov     104(%rsp), %r13         # r13 = C
        mov     112(%rsp), %rbp         # rbp = D
        # r8 = tmp, xmm0 = alpha, xmm1 = beta (unchanged from entry)

# ---------------------------------------------------------------------------
# Pass 1: tmp = alpha * A * B
#   r9 = row of A, r10 = row of tmp, rax = B + (k*nj + aj),
#   rdi = aj (column index), rdx = k, r11 = nk, rcx = nj*8
# ---------------------------------------------------------------------------
        mov     (%rsp), %r11            # r11 = nk
        mov     %r15, %rcx
        shl     $3, %rcx                # rcx = nj*8 (row stride of B and tmp)
        xor     %esi, %esi              # i = 0
.Lrow1:
        mov     %rsi, %rax
        imul    %r11, %rax              # i*nk
        lea     (%rbx,%rax,8), %r9      # r9 = A + i*nk
        mov     %rsi, %rax
        imul    %r15, %rax              # i*nj
        lea     (%r8,%rax,8), %r10      # r10 = tmp + i*nj
        xor     %edi, %edi              # rdi = aj = 0

.Lc16:                                  # ---- 16-column chunk: ymm8..ymm11
        lea     16(%rdi), %rax
        cmp     %r15, %rax
        ja      .Lc4
        vpxor   %ymm8, %ymm8, %ymm8
        vpxor   %ymm9, %ymm9, %ymm9
        vpxor   %ymm10, %ymm10, %ymm10
        vpxor   %ymm11, %ymm11, %ymm11
        lea     (%r12,%rdi,8), %rax     # rax = &B[0][aj]
        xor     %edx, %edx              # k = 0
.Lk16:
        vmulsd  (%r9,%rdx,8), %xmm0, %xmm2      # xmm2 = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2
        vmulpd  (%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        vmulpd  32(%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9
        vmulpd  64(%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm10, %ymm10
        vmulpd  96(%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm11, %ymm11
        add     %rcx, %rax              # next row of B
        inc     %rdx
        cmp     %r11, %rdx
        jb      .Lk16
        vmovupd %ymm8, (%r10,%rdi,8)
        vmovupd %ymm9, 32(%r10,%rdi,8)
        vmovupd %ymm10, 64(%r10,%rdi,8)
        vmovupd %ymm11, 96(%r10,%rdi,8)
        add     $16, %rdi
        jmp     .Lc16

.Lc4:                                   # ---- 4-column chunk: ymm8
        lea     4(%rdi), %rax
        cmp     %r15, %rax
        ja      .Lcs
        vpxor   %ymm8, %ymm8, %ymm8
        lea     (%r12,%rdi,8), %rax
        xor     %edx, %edx
.Lk4:
        vmulsd  (%r9,%rdx,8), %xmm0, %xmm2
        vbroadcastsd %xmm2, %ymm2
        vmulpd  (%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        add     %rcx, %rax
        inc     %rdx
        cmp     %r11, %rdx
        jb      .Lk4
        vmovupd %ymm8, (%r10,%rdi,8)
        add     $4, %rdi
        jmp     .Lc4

.Lcs:                                   # ---- scalar remainder columns
        cmp     %r15, %rdi
        jae     .Lrow1done
        vpxor   %xmm4, %xmm4, %xmm4     # acc = 0
        lea     (%r12,%rdi,8), %rax     # rax = &B[0][j]
        xor     %edx, %edx
.Lks:
        vmulsd  (%r9,%rdx,8), %xmm0, %xmm2      # alpha * A[i][k]
        vmulsd  (%rax), %xmm2, %xmm2            # * B[k][j]
        vaddsd  %xmm2, %xmm4, %xmm4
        add     %rcx, %rax
        inc     %rdx
        cmp     %r11, %rdx
        jb      .Lks
        vmovsd  %xmm4, (%r10,%rdi,8)
        inc     %rdi
        jmp     .Lcs

.Lrow1done:
        inc     %rsi
        cmp     %r14, %rsi
        jb      .Lrow1

# ---------------------------------------------------------------------------
# Pass 2: D = beta * D + tmp * C
#   rdi = row of tmp, rbx = row of D, r9 = C + (j*nl + l),
#   r10 = l, rdx = j, r11 = nl, rcx = nl*8, ymm6 = beta
# ---------------------------------------------------------------------------
        vbroadcastsd %xmm1, %ymm6       # ymm6 = beta
        mov     8(%rsp), %r11           # r11 = nl
        mov     %r11, %rcx
        shl     $3, %rcx                # rcx = nl*8 (row stride of C and D)
        xor     %esi, %esi              # i = 0
.Lrow2:
        mov     %rsi, %rax
        imul    %r15, %rax              # i*nj
        lea     (%r8,%rax,8), %rdi      # rdi = tmp + i*nj
        mov     %rsi, %rax
        imul    %r11, %rax              # i*nl
        lea     (%rbp,%rax,8), %rbx     # rbx = D + i*nl
        xor     %r10d, %r10d            # l = 0

.Ll16:                                  # ---- 16-column chunk: ymm0..ymm3
        lea     16(%r10), %rax
        cmp     %r11, %rax
        ja      .Ll4
        vmulpd  (%rbx,%r10,8), %ymm6, %ymm0     # beta * D[i][l..l+3]
        vmulpd  32(%rbx,%r10,8), %ymm6, %ymm1
        vmulpd  64(%rbx,%r10,8), %ymm6, %ymm2
        vmulpd  96(%rbx,%r10,8), %ymm6, %ymm3
        lea     (%r13,%r10,8), %r9      # r9 = &C[0][l]
        xor     %edx, %edx              # j = 0
.Lj16:
        vbroadcastsd (%rdi,%rdx,8), %ymm5       # tmp[i][j]
        vmulpd  (%r9), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  32(%r9), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  64(%r9), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  96(%r9), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        add     %rcx, %r9               # next row of C
        inc     %rdx
        cmp     %r15, %rdx
        jb      .Lj16
        vmovupd %ymm0, (%rbx,%r10,8)
        vmovupd %ymm1, 32(%rbx,%r10,8)
        vmovupd %ymm2, 64(%rbx,%r10,8)
        vmovupd %ymm3, 96(%rbx,%r10,8)
        add     $16, %r10
        jmp     .Ll16

.Ll4:                                   # ---- 4-column chunk: ymm0
        lea     4(%r10), %rax
        cmp     %r11, %rax
        ja      .Lsc2
        vmulpd  (%rbx,%r10,8), %ymm6, %ymm0
        lea     (%r13,%r10,8), %r9
        xor     %edx, %edx
.Lj4:
        vbroadcastsd (%rdi,%rdx,8), %ymm5
        vmulpd  (%r9), %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     %rcx, %r9
        inc     %rdx
        cmp     %r15, %rdx
        jb      .Lj4
        vmovupd %ymm0, (%rbx,%r10,8)
        add     $4, %r10
        jmp     .Ll4

.Lsc2:                                  # ---- scalar remainder columns
        cmp     %r11, %r10
        jae     .Lrow2done
        vmulsd  (%rbx,%r10,8), %xmm1, %xmm0     # beta * D[i][l]
        lea     (%r13,%r10,8), %r9
        xor     %edx, %edx
.Ljsc:
        vmovsd  (%rdi,%rdx,8), %xmm2            # tmp[i][j]
        vmulsd  (%r9), %xmm2, %xmm2             # * C[j][l]
        vaddsd  %xmm2, %xmm0, %xmm0
        add     %rcx, %r9
        inc     %rdx
        cmp     %r15, %rdx
        jb      .Ljsc
        vmovsd  %xmm0, (%rbx,%r10,8)
        inc     %r10
        jmp     .Lsc2

.Lrow2done:
        inc     %rsi
        cmp     %r14, %rsi
        jb      .Lrow2

        vzeroupper
        add     $40, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2

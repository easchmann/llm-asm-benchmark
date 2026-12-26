# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha * A * B + beta * C, row-major, all matrices arbitrary sizes >= 1.
#
# System V AMD64 calling convention:
#   rdi = ni      rsi = nj     rdx = nk
#   xmm0 = alpha  xmm1 = beta
#   rcx = C       r8 = A       r9 = B
#
# 256-bit AVX (4 doubles/iteration) for the main loops, VEX scalar double ops
# for the nj % 4 tails. Only AVX1 instructions are used (no AVX-512).
# Broadcasts are done through a small stack scratch slot (memory-form
# vbroadcastsd) to avoid any dependence on AVX2 register-broadcast forms.

    .text
    .p2align 4
    .globl gemm
    .type   gemm, @function
gemm:
    # Save callee-saved registers used below.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # 8-byte scratch slot for broadcasts

    # Register assignment:
    #   rbx = &A[i][k]        (walks A: +8 per k lands on A[i+1][0])
    #   rbp = &C[i][0]        (advance 8*nj bytes per row i)
    #   r12 = i loop counter  (counts down from ni)
    #   r13 = &B[k][0]        (reset to B each row i, +8*nj bytes per k)
    #   r14 = nj & ~3         (number of full 4-double vectors per row)
    #   r15 = k loop counter  (counts down from nk)
    #   rax = column index j within one row
    #   rsi = nj (kept: inner-loop bound and row-stride source)
    #   rdx = nk (kept: reset value of the k counter)
    #   rdi = B base pointer
    #   xmm0 = alpha          xmm1 = beta
    #   ymm2 = alpha*A[i][k]  (broadcast)
    #   ymm3 = beta           (broadcast)
    #   (%rsp) = 8-byte scratch used for the broadcasts

    mov     %rdi, %r12              # r12 = ni (save before rdi is reused)
    mov     %rsi, %r14
    and     $-4, %r14               # r14 = nj - (nj % 4)
    mov     %r9, %rdi               # rdi = B base pointer
    mov     %r8, %rbx               # rbx = A base pointer
    mov     %rcx, %rbp              # rbp = C base pointer

    vmovsd  %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm3      # ymm3 = beta in all four lanes (fixed)

.Louter:                            # ---- loop over rows i ----
    mov     %rdx, %r15              # r15 = nk
    mov     %rdi, %r13              # r13 = B (start of row k = 0)

    # ---- pass 1: scale row i of C by beta ----
    xor     %eax, %eax
.Lbetavec:
    cmp     %r14, %rax
    jae     .Lbetatail
    vmovupd (%rbp,%rax,8), %ymm0    # C[i][j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0     # *= beta
    vmovupd %ymm0, (%rbp,%rax,8)
    add     $4, %rax
    jmp     .Lbetavec
.Lbetatail:
    cmp     %rsi, %rax              # remaining nj % 4 columns
    jae     .Lbetasetup
    vmovsd  (%rbp,%rax,8), %xmm4    # C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4     # *= beta
    vmovsd  %xmm4, (%rbp,%rax,8)
    inc     %rax
    jmp     .Lbetatail

.Lbetasetup:
    # ---- pass 2: accumulate alpha*A[i][k]*B[k][j] over k ----
.Lkloop:
    vmovsd  (%rbx), %xmm2           # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # *= alpha (low lane holds product)
    vmovsd  %xmm2, (%rsp)
    vbroadcastsd (%rsp), %ymm2      # ymm2 = alpha*A[i][k] in all lanes

    xor     %eax, %eax              # restart column index for this k
.Ljvec:
    cmp     %r14, %rax
    jae     .Ljtail
    vmovupd (%rbp,%rax,8), %ymm0    # C[i][j..j+3]
    vmovupd (%r13,%rax,8), %ymm1    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # alpha*A[i][k] * B[k][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate into C row
    vmovupd %ymm0, (%rbp,%rax,8)
    add     $4, %rax
    jmp     .Ljvec
.Ljtail:
    cmp     %rsi, %rax
    jae     .Lkdnext
    vmovsd  (%r13,%rax,8), %xmm4    # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4     # * alpha*A[i][k] (low lane of xmm2)
    vaddsd  (%rbp,%rax,8), %xmm4, %xmm4   # += C[i][j]
    vmovsd  %xmm4, (%rbp,%rax,8)
    inc     %rax
    jmp     .Ljtail

.Lkdnext:
    add     $8, %rbx                # next A[i][k] (nk of these walks rbx
                                    # exactly to A[i+1][0])
    lea     (%r13,%rsi,8), %r13     # next row of B (stride 8*nj bytes)
    dec     %r15
    jnz     .Lkloop

    lea     (%rbp,%rsi,8), %rbp     # next row of C (stride 8*nj bytes)
    dec     %r12
    jnz     .Louter

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemm, .-gemm

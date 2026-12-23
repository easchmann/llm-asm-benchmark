# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes C = alpha * A * B + beta * C, where A is ni x nk, B is nk x nj,
# and C is ni x nj, all row-major.
#
# System V AMD64 calling convention:
#   rdi = ni      rsi = nj     rdx = nk
#   xmm0 = alpha  xmm1 = beta
#   rcx = C       r8 = A       r9 = B
#
# Uses AVX (256-bit, 4 doubles per iteration) for the main loops and
# VEX-encoded scalar double ops (SSE2-class) for the nj % 4 tails.

    .text
    .p2align 4
    .globl gemm
gemm:
    # Save all callee-saved registers we use.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register assignment:
    #   rbx = &A[i][k]        (walks A row by row, +8 per k)
    #   rbp = &C[i][0]        (advance by 8*nj per row i)
    #   r12 = i loop counter  (counts down from ni)
    #   r13 = &B[k][0]        (advance by 8*nj per k)
    #   r14 = nj & ~3         (number of full 4-double vectors per row)
    #   r15 = k loop counter  (counts down from nk)
    #   rax = j element offset within a row
    #   rsi = nj (kept: inner loop bound and row-stride source)
    #   rdx = nk (kept: reset value of the k counter)
    #   rdi = B base pointer
    #   xmm0 = alpha          xmm1 = beta
    #   ymm2 = alpha * A[i][k] broadcast
    #   ymm3 = beta broadcast (per row i)

    mov     %rdi, %r12              # r12 = ni (save before rdi is reused)
    mov     %rsi, %r14
    and     $-4, %r14               # r14 = nj mod 4 stripped (full vectors)
    mov     %r9, %rdi               # rdi = B base pointer
    mov     %r8, %rbx               # rbx = A base pointer
    mov     %rcx, %rbp              # rbp = C base pointer

.Louter:                            # loop over rows i of A / C
    # ---- Pass 1: scale C row i by beta --------------------------------
    vbroadcastsd %xmm1, %ymm3        # ymm3 = beta in every lane
    xor     %eax, %eax
.Lbetavec:
    cmp     %r14, %rax
    jae     .Lbetatail
    vmovupd (%rbp,%rax,8), %ymm0     # load C[i][j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0      # *= beta
    vmovupd %ymm0, (%rbp,%rax,8)     # store back
    add     $4, %rax
    jmp     .Lbetavec
.Lbetatail:
    cmp     %rsi, %rax
    jae     .Lbetadone
    vmovsd  (%rbp,%rax,8), %xmm4     # load C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4      # *= beta
    vmovsd  %xmm4, (%rbp,%rax,8)     # store back
    inc     %rax
    jmp     .Lbetatail
.Lbetadone:

    # ---- Pass 2: accumulate alpha * A[i][k] * B[k][j] over k -----------
    mov     %rdx, %r15               # r15 = nk
    mov     %rdi, %r13               # r13 = B (reset to base each row i)

.Lkloop:
    # ymm2 = alpha * A[i][k] broadcast into all 4 lanes
    vmovsd  (%rbx), %xmm2            # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2      # * alpha (low lane holds the product)
    vbroadcastsd %xmm2, %ymm2

    xor     %eax, %eax
.Ljvec:
    cmp     %r14, %rax
    jae     .Ljtail
    vmovupd (%rbp,%rax,8), %ymm0     # C[i][j..j+3]
    vmovupd (%r13,%rax,8), %ymm1     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1      # alpha*A[i][k] * B[k][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0      # += C
    vmovupd %ymm0, (%rbp,%rax,8)     # store back
    add     $4, %rax
    jmp     .Ljvec
.Ljtail:
    cmp     %rsi, %rax
    jae     .Ljdone
    vmovsd  (%r13,%rax,8), %xmm4     # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4      # * alpha*A[i][k]
    vaddsd  (%rbp,%rax,8), %xmm4, %xmm4   # += C[i][j]
    vmovsd  %xmm4, (%rbp,%rax,8)     # store back
    inc     %rax
    jmp     .Ljtail
.Ljdone:

    add     $8, %rbx                 # next element of A row i (nk*8 total
                                     # advances rbx exactly to A[i+1][0])
    lea     (%r13,%rsi,8), %r13      # next row of B (stride 8*nj bytes)
    dec     %r15
    jnz     .Lkloop

    lea     (%rbp,%rsi,8), %rbp      # next row of C (stride 8*nj bytes)
    dec     %r12
    jnz     .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

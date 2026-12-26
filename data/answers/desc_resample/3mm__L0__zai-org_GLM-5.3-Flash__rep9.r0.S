# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# Computes:
#   E = A * B   (ni x nk) * (nk x nj)
#   F = C * D   (nj x nm) * (nm x nl)
#   G = E * F   (ni x nj) * (nj x nl)
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (256-bit loads, broadcasts, mul/add) plus scalar SSE/AVX tails.

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # keep all sizes / E pointer in callee-saved registers
    mov     %rdi, %rbx          # rbx = ni
    mov     %rsi, %rbp          # rbp = nj
    mov     %rdx, %r12          # r12 = nk
    mov     %rcx, %r13          # r13 = nl
    mov     %r8,  %r14          # r14 = nm
    mov     %r9,  %r15          # r15 = E base

    # stack arguments (after 6 pushes: arg7 is at 56(%rsp))
    #   56: A, 64: B, 72: F, 80: C, 88: D, 96: G

# -----------------------------------------------------------------
# Part 1: E[i][j] = sum_k A[i][k] * B[k][j]
#   r10 = A base, r11 = B base, rdi = E row ptr, rdx = A row ptr
#   s2 (B row stride) = nj -> (%rbp), K = nk -> %r12, J = nj, I = ni
# -----------------------------------------------------------------
    mov     56(%rsp), %r10
    mov     64(%rsp), %r11
    mov     %r15, %rdi          # E row pointer
    mov     %r10, %rdx          # A row pointer
    mov     %rbx, %rsi          # row counter (ni)
.L1row:
    xor     %r8d, %r8d          # j = 0
.L1j4:
    mov     %rbp, %rax
    sub     %r8, %rax           # remaining columns
    cmp     $4, %rax
    jl      .L1jt

    # ---- 4-column chunk, two accumulators, k unrolled by 2 ----
    mov     %rdx, %rax          # &A[i][k]
    lea     (%r11,%r8,8), %r9   # &B[k][j]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    mov     %r12, %rcx
    shr     $1, %rcx
    jz      .L1odd
.L1pair:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vbroadcastsd 8(%rax), %ymm2
    vmovupd (%r9,%rbp,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $16, %rax
    lea     (%r9,%rbp,8), %r9
    lea     (%r9,%rbp,8), %r9
    dec     %rcx
    jnz     .L1pair
.L1odd:
    test    $1, %r12
    jz      .L1comb
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
.L1comb:
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    jmp     .L1j4

    # ---- scalar tail (1..3 columns) ----
.L1jt:
    test    %rax, %rax
    jz      .L1rowend
.L1jtl:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdx, %r10
    lea     (%r11,%r8,8), %r9
    mov     %r12, %rcx
.L1st:
    vmovsd  (%r10), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    lea     (%r9,%rbp,8), %r9
    dec     %rcx
    jnz     .L1st
    vmovsd  %xmm0, (%rdi,%r8,8)
    inc     %r8
    dec     %rax
    jnz     .L1jtl
.L1rowend:
    lea     (%rdx,%r12,8), %rdx     # next A row
    lea     (%rdi,%rbp,8), %rdi     # next E row
    dec     %rsi
    jnz     .L1row

# -----------------------------------------------------------------
# Part 2: F[i][j] = sum_k C[i][k] * D[k][j]
#   r10 = C base, r11 = D base, rdi = F row ptr, rdx = C row ptr
#   s2 (D row stride) = nl -> (%r13), K = nm -> %r14, J = nl, I = nj
# -----------------------------------------------------------------
    mov     80(%rsp), %r10
    mov     88(%rsp), %r11
    mov     72(%rsp), %rdi      # F row pointer
    mov     %r10, %rdx          # C row pointer
    mov     %rbp, %rsi          # row counter (nj)
.L2row:
    xor     %r8d, %r8d          # j = 0
.L2j4:
    mov     %r13, %rax
    sub     %r8, %rax
    cmp     $4, %rax
    jl      .L2jt

    mov     %rdx, %rax          # &C[i][k]
    lea     (%r11,%r8,8), %r9   # &D[k][j]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    mov     %r14, %rcx
    shr     $1, %rcx
    jz      .L2odd
.L2pair:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vbroadcastsd 8(%rax), %ymm2
    vmovupd (%r9,%r13,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $16, %rax
    lea     (%r9,%r13,8), %r9
    lea     (%r9,%r13,8), %r9
    dec     %rcx
    jnz     .L2pair
.L2odd:
    test    $1, %r14
    jz      .L2comb
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
.L2comb:
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    jmp     .L2j4

.L2jt:
    test    %rax, %rax
    jz      .L2rowend
.L2jtl:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdx, %r10
    lea     (%r11,%r8,8), %r9
    mov     %r14, %rcx
.L2st:
    vmovsd  (%r10), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    lea     (%r9,%r13,8), %r9
    dec     %rcx
    jnz     .L2st
    vmovsd  %xmm0, (%rdi,%r8,8)
    inc     %r8
    dec     %rax
    jnz     .L2jtl
.L2rowend:
    lea     (%rdx,%r14,8), %rdx     # next C row
    lea     (%rdi,%r13,8), %rdi     # next F row
    dec     %rsi
    jnz     .L2row

# -----------------------------------------------------------------
# Part 3: G[i][j] = sum_k E[i][k] * F[k][j]
#   r15 = E base, r11 = F base, rdi = G row ptr, rdx = E row ptr
#   s2 (F row stride) = nl -> (%r13), K = nj -> %rbp, J = nl, I = ni
# -----------------------------------------------------------------
    mov     72(%rsp), %r11
    mov     96(%rsp), %rdi      # G row pointer
    mov     %r15, %rdx          # E row pointer
    mov     %rbx, %rsi          # row counter (ni)
.L3row:
    xor     %r8d, %r8d          # j = 0
.L3j4:
    mov     %r13, %rax
    sub     %r8, %rax
    cmp     $4, %rax
    jl      .L3jt

    mov     %rdx, %rax          # &E[i][k]
    lea     (%r11,%r8,8), %r9   # &F[k][j]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    mov     %rbp, %rcx
    shr     $1, %rcx
    jz      .L3odd
.L3pair:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vbroadcastsd 8(%rax), %ymm2
    vmovupd (%r9,%r13,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $16, %rax
    lea     (%r9,%r13,8), %r9
    lea     (%r9,%r13,8), %r9
    dec     %rcx
    jnz     .L3pair
.L3odd:
    test    $1, %rbp
    jz      .L3comb
    vbroadcastsd (%rax), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
.L3comb:
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)
    add     $4, %r8
    jmp     .L3j4

.L3jt:
    test    %rax, %rax
    jz      .L3rowend
.L3jtl:
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdx, %r10
    lea     (%r11,%r8,8), %r9
    mov     %rbp, %rcx
.L3st:
    vmovsd  (%r10), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r10
    lea     (%r9,%r13,8), %r9
    dec     %rcx
    jnz     .L3st
    vmovsd  %xmm0, (%rdi,%r8,8)
    inc     %r8
    dec     %rax
    jnz     .L3jtl
.L3rowend:
    lea     (%rdx,%rbp,8), %rdx     # next E row
    lea     (%rdi,%r13,8), %rdi     # next G row
    dec     %rsi
    jnz     .L3row

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, .-mm3

# trmm: unit lower-triangular left-side multiply
#   void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes, for each row i in increasing order:
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# Row i reads only rows k > i and writes only row i, so the increasing-i
# traversal needs no temporaries.  The diagonal/upper triangle of A are
# never touched (the k loop by construction starts at k = i+1).
#
# Register map:
#   rdi = m                    rsi = 8n-128 (16-wide j limit)
#   rbx = 8n (B row stride)    rdx = 8n-32  (4-wide j limit)
#   r12 = 8m (A col stride)    rcx = 8n-16  (2-wide j limit)
#   r8  = i                    r9  = &B[i][0]
#   r10 = &A[i+1][i]           r11 = j byte offset in current row
#   rbp = m-1-i (k trip count) r13 = k down-counter
#   r14 = &B[k][j-block]       r15 = &A[k][i]
#   rax = scratch / block base
#   ymm1..ymm4 = accumulators, ymm5 = A[k][i] broadcast, ymm6 = product
#   ymm15 = alpha x4 (low xmm15 = alpha x2, scalar path uses xmm0)

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx
    shl     $3, %rbx                # rbx  = 8*n
    mov     %rdi, %r12
    shl     $3, %r12                # r12  = 8*m
    mov     %rcx, %r9               # r9   = B  = &B[0][0]
    lea     (%rdx,%r12), %r10       # r10  = A + 8m = &A[1][0]   (i = 0)
    lea     -128(%rbx), %rsi        # 16-wide j limit
    lea     -32(%rbx), %rdx         # 4-wide  j limit
    lea     -16(%rbx), %rcx         # 2-wide  j limit
    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha in all four lanes (AVX2)
    xor     %r8d, %r8d              # i = 0

    .p2align 4
.Ltrmm_row:
    mov     %rdi, %rbp
    sub     %r8, %rbp
    dec     %rbp                    # rbp = m-1-i = number of k terms
    xor     %r11d, %r11d            # j byte offset = 0

    # ------------------- 16 doubles per block -------------------
    .p2align 4
.Ltrmm_w16:
    cmp     %rsi, %r11
    jg      .Ltrmm_w16_done         # continue while r11 <= 8n-128
    lea     (%r9,%r11), %rax        # rax = &B[i][j]
    vmovupd (%rax), %ymm1           # acc = B[i][j..j+15]
    vmovupd 32(%rax), %ymm2
    vmovupd 64(%rax), %ymm3
    vmovupd 96(%rax), %ymm4
    lea     (%rax,%rbx), %r14       # r14 = &B[i+1][j]
    mov     %r10, %r15              # r15 = &A[i+1][i]
    mov     %rbp, %r13
    test    %r13, %r13
    jz      .Ltrmm_w16_scale        # zero-trip inner loop (last row)
    .p2align 4
.Ltrmm_w16_k:
    vbroadcastsd (%r15), %ymm5      # ymm5 = A[k][i] in all lanes
    vmulpd  (%r14), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  32(%r14), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  64(%r14), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmulpd  96(%r14), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    add     %r12, %r15              # &A[k+1][i]
    add     %rbx, %r14              # &B[k+1][j]
    dec     %r13
    jnz     .Ltrmm_w16_k
.Ltrmm_w16_scale:
    vmulpd  %ymm15, %ymm1, %ymm1    # alpha * (B[i] + sum)
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, 32(%rax)
    vmovupd %ymm3, 64(%rax)
    vmovupd %ymm4, 96(%rax)
    add     $128, %r11
    jmp     .Ltrmm_w16
.Ltrmm_w16_done:

    # ------------------- 4 doubles per block --------------------
    .p2align 4
.Ltrmm_w4:
    cmp     %rdx, %r11
    jg      .Ltrmm_w4_done          # continue while r11 <= 8n-32
    lea     (%r9,%r11), %rax        # rax = &B[i][j]
    vmovupd (%rax), %ymm1           # acc = B[i][j..j+3]
    lea     (%rax,%rbx), %r14       # r14 = &B[i+1][j]
    mov     %r10, %r15              # r15 = &A[i+1][i]
    mov     %rbp, %r13
    test    %r13, %r13
    jz      .Ltrmm_w4_scale
    .p2align 4
.Ltrmm_w4_k:
    vbroadcastsd (%r15), %ymm5      # ymm5 = A[k][i] in all lanes
    vmulpd  (%r14), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    add     %r12, %r15
    add     %rbx, %r14
    dec     %r13
    jnz     .Ltrmm_w4_k
.Ltrmm_w4_scale:
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    add     $32, %r11
    jmp     .Ltrmm_w4
.Ltrmm_w4_done:

    # ------------------- 2 doubles (once) -----------------------
    cmp     %rcx, %r11
    jg      .Ltrmm_w2_done          # run once if r11 <= 8n-16
    lea     (%r9,%r11), %rax        # rax = &B[i][j]
    vmovupd (%rax), %xmm1           # acc = B[i][j..j+1]
    lea     (%rax,%rbx), %r14       # r14 = &B[i+1][j]
    mov     %r10, %r15              # r15 = &A[i+1][i]
    mov     %rbp, %r13
    test    %r13, %r13
    jz      .Ltrmm_w2_scale
    .p2align 4
.Ltrmm_w2_k:
    vmovddup (%r15), %xmm5          # xmm5 = [A[k][i], A[k][i]]
    vmulpd  (%r14), %xmm5, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    add     %r12, %r15
    add     %rbx, %r14
    dec     %r13
    jnz     .Ltrmm_w2_k
.Ltrmm_w2_scale:
    vmulpd  %xmm15, %xmm1, %xmm1    # xmm15 = [alpha, alpha]
    vmovupd %xmm1, (%rax)
    add     $16, %r11
.Ltrmm_w2_done:

    # ------------------- 1 double (once) ------------------------
    cmp     %rbx, %r11
    jge     .Ltrmm_w1_done          # run once if r11 < 8n
    lea     (%r9,%r11), %rax        # rax = &B[i][j]
    vmovsd  (%rax), %xmm1           # acc = B[i][j]
    lea     (%rax,%rbx), %r14       # r14 = &B[i+1][j]
    mov     %r10, %r15              # r15 = &A[i+1][i]
    mov     %rbp, %r13
    test    %r13, %r13
    jz      .Ltrmm_w1_scale
    .p2align 4
.Ltrmm_w1_k:
    vmovsd  (%r15), %xmm5           # xmm5 = A[k][i]
    vmulsd  (%r14), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    add     %r12, %r15
    add     %rbx, %r14
    dec     %r13
    jnz     .Ltrmm_w1_k
.Ltrmm_w1_scale:
    vmulsd  %xmm0, %xmm1, %xmm1     # scalar alpha
    vmovsd  %xmm1, (%rax)
.Ltrmm_w1_done:

    # ------------------- next row -------------------------------
    add     %rbx, %r9               # &B[i+1][0]
    lea     8(%r10,%r12), %r10      # &A[i+2][i+1] = advance 8*(m+1)
    inc     %r8
    cmp     %rdi, %r8
    jl      .Ltrmm_row              # while i < m

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

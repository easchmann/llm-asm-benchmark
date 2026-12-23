# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes, for each row i of C:
#   C[i][j] = beta*C[i][j]
#   C[i][j] += (alpha * A[i][k]) * B[k][j]   for k = 0..nk-1, j = 0..nj-1
#
# GNU assembler, AT&T syntax, x86-64 Linux. Uses AVX/AVX2 (no AVX-512).

    .text
    .globl  gemm
    .p2align 4, 0x90
gemm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    # ---- stable assignments ----
    mov     r12, rdi                # i loop counter = ni
    mov     r13, rsi                # nj (elements)
    lea     rbx, [rdx*8]            # A row stride in bytes = nk*8
    lea     r14, [rsi*8]            # C/B row stride in bytes = nj*8
    mov     r15, rcx                # r15 = pointer to current C row
    mov     rbp, r8                 # rbp = pointer to current A row
    mov     r8, rdx                 # r8 = nk (rdx is scratch from here on)
    vbroadcastsd ymm1, xmm1        # ymm1 = beta in all lanes

.Li_loop:
    # ================= Phase 0: entire C row *= beta =================
    mov     rax, r15                # running C row pointer
    mov     rdi, r13                # nj
    mov     rcx, rdi
    and     rcx, 3                  # tail count = nj mod 4
    shr     rdi, 2                  # block count = floor(nj/4)
    test    rdi, rdi
    jz      .Ls_tail
.Ls_vec:
    vmulpd  ymm3, ymm1, [rax]       # 4 doubles: beta * C[i][j..j+3]
    vmovupd [rax], ymm3
    add     rax, 32
    dec     rdi
    jnz     .Ls_vec
.Ls_tail:
    test    rcx, rcx
    jz      .Lphase1
.Ls_tail_loop:
    vmulsd  xmm3, xmm1, [rax]       # scalar: beta * C[i][j]
    vmovsd  [rax], xmm3
    add     rax, 8
    dec     rcx
    jnz     .Ls_tail_loop

    # ================= Phase 1: k loop with rank-1 update =================
.Lphase1:
    mov     r10, r9                 # r10 = running B pointer (row-by-row)
    mov     rsi, rbp                # rsi = running A row element pointer
    mov     r11, r8                 # k loop counter = nk
.Lk_loop:
    vmulsd  xmm2, xmm0, [rsi]       # s = alpha * A[i][k]   (rounded first,
    add     rsi, 8                  #  matching (alpha*A[i][k])*B[k][j])
    vbroadcastsd ymm2, xmm2         # ymm2 = s in all lanes (AVX2)

    mov     rax, r15                # running C row pointer
    mov     rdi, r13                # nj
    mov     rdx, rdi
    and     rdx, 3                  # tail count = nj mod 4
    shr     rdi, 2                  # block count = floor(nj/4)
    test    rdi, rdi
    jz      .Lk_tail
.Lk_vec:
    vmulpd  ymm3, ymm2, [r10]       # s * B[k][j..j+3]
    vaddpd  ymm3, ymm3, [rax]       # + C[i][j..j+3]
    vmovupd [rax], ymm3
    add     rax, 32
    add     r10, 32
    dec     rdi
    jnz     .Lk_vec
.Lk_tail:
    test    rdx, rdx
    jz      .Lk_next
.Lk_tail_loop:
    vmulsd  xmm3, xmm2, [r10]       # s * B[k][j]
    vaddsd  xmm3, xmm3, [rax]       # + C[i][j]
    vmovsd  [rax], xmm3
    add     rax, 8
    add     r10, 8
    dec     rdx
    jnz     .Lk_tail_loop
.Lk_next:
    # r10 has advanced by exactly nj*8 = r14 bytes this k, so it now
    # already points at the start of the next row of B.
    dec     r11
    jnz     .Lk_loop

    # advance to next row of C and next row of A
    add     r15, r14                # C row += nj*8
    add     rbp, rbx                # A row += nk*8
    dec     r12
    jnz     .Li_loop

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

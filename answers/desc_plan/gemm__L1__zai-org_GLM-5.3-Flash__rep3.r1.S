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
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- stable assignments ----
    mov     %rdi, %r12              # i loop counter = ni
    mov     %rsi, %r13              # nj (elements)
    mov     %rdx, %rbx
    shl     $3, %rbx                # A row stride in bytes = nk*8
    mov     %rsi, %r14
    shl     $3, %r14                # C/B row stride in bytes = nj*8
    mov     %rcx, %r15              # r15 = pointer to current C row
    mov     %r8, %rbp               # rbp = pointer to current A row
    mov     %rdx, %r8               # r8 = nk (rdx is scratch from here on)
    vbroadcastsd %xmm1, %ymm1      # ymm1 = beta in all lanes

.Li_loop:
    # ================= Phase 0: entire C row *= beta =================
    mov     %r15, %rax              # running C row pointer
    mov     %r13, %rdi              # nj
    mov     %rdi, %rcx
    and     $3, %rcx                # tail count = nj mod 4
    shr     $2, %rdi                # block count = floor(nj/4)
    test    %rdi, %rdi
    jz      .Ls_tail
.Ls_vec:
    vmulpd  (%rax), %ymm1, %ymm3   # 4 doubles: beta * C[i][j..j+3]
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    dec     %rdi
    jnz     .Ls_vec
.Ls_tail:
    test    %rcx, %rcx
    jz      .Lphase1
.Ls_tail_loop:
    vmulsd  (%rax), %xmm1, %xmm3   # scalar: beta * C[i][j]
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Ls_tail_loop

    # ================= Phase 1: k loop with rank-1 update =================
.Lphase1:
    mov     %r9, %r10               # r10 = running B pointer (row-by-row)
    mov     %rbp, %rsi              # rsi = running A row element pointer
    mov     %r8, %r11               # k loop counter = nk
.Lk_loop:
    vmulsd  (%rsi), %xmm0, %xmm2   # s = alpha * A[i][k]   (rounded first,
    add     $8, %rsi                #  matching (alpha*A[i][k])*B[k][j])
    vbroadcastsd %xmm2, %ymm2      # ymm2 = s in all lanes (AVX2)

    mov     %r15, %rax              # running C row pointer
    mov     %r13, %rdi              # nj
    mov     %rdi, %rdx
    and     $3, %rdx                # tail count = nj mod 4
    shr     $2, %rdi                # block count = floor(nj/4)
    test    %rdi, %rdi
    jz      .Lk_tail
.Lk_vec:
    vmulpd  (%r10), %ymm2, %ymm3   # s * B[k][j..j+3]
    vaddpd  (%rax), %ymm3, %ymm3   # + C[i][j..j+3]
    vmovupd %ymm3, (%rax)
    add     $32, %rax
    add     $32, %r10
    dec     %rdi
    jnz     .Lk_vec
.Lk_tail:
    test    %rdx, %rdx
    jz      .Lk_next
.Lk_tail_loop:
    vmulsd  (%r10), %xmm2, %xmm3   # s * B[k][j]
    vaddsd  (%rax), %xmm3, %xmm3   # + C[i][j]
    vmovsd  %xmm3, (%rax)
    add     $8, %rax
    add     $8, %r10
    dec     %rdx
    jnz     .Lk_tail_loop
.Lk_next:
    # r10 has advanced by exactly nj*8 = r14 bytes this k, so it now
    # already points at the start of the next row of B.
    dec     %r11
    jnz     .Lk_loop

    # advance to next row of C and next row of A
    add     %r14, %r15              # C row += nj*8
    add     %rbx, %rbp              # A row += nk*8
    dec     %r12
    jnz     .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

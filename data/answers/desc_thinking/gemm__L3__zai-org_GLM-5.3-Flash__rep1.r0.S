# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes C = beta*C + alpha*(A*B), with A (ni x nk), B (nk x nj),
# C (ni x nj), all row-major.
#
# Strategy: process C one row at a time.
#   Phase 1: scale the C row by beta.
#   Phase 2: for each k, broadcast alpha*A[i][k] and do
#            C_row[:] += (alpha*A[i][k]) * B[k][:], vectorized 4 doubles
#            at a time with AVX (256-bit), scalar (VEX 128-bit) tail.
#
# The k-loop advances the A-row pointer element by element and the
# B-row pointer row by row, so by the end of the k-loop the A pointer
# already points at the next row of A.

    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # realign stack to 16 bytes

    # ymm6 = alpha broadcast to all lanes, ymm4 = beta broadcast
    vbroadcastsd %xmm0, %ymm6
    vbroadcastsd %xmm1, %ymm4

    mov     %rsi, %rbx
    shl     $3, %rbx                 # rbx = nj*8  (row stride in bytes)
    mov     %rsi, %r14
    and     $-4, %r14                # r14 = nj & ~3  (vector part length)
    mov     %rsi, %r15
    and     $3, %r15                 # r15 = nj & 3   (scalar tail length)

    mov     %rcx, %r12               # r12 = current row of C
    mov     %r8, %r13                # r13 = current row of A
    shl     $3, %rdx                 # rdx = nk*8  (A row stride in bytes)

.Lrow_loop:                          # ---- for each row i of C ----
    # ---- Phase 1: C_row *= beta ----
    mov     %r12, %r10
    mov     %r14, %rax
    test    %rax, %rax
    jz      .Ls_tail
.Ls_vec:
    vmovupd (%r10), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    sub     $4, %rax
    jnz     .Ls_vec
.Ls_tail:
    lea     (%r12,%r14,8), %r10      # first remaining element
    mov     %r15, %rax
    test    %rax, %rax
    jz      .Ls_done
.Ls_tail_loop:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    sub     $1, %rax
    jnz     .Ls_tail_loop
.Ls_done:

    # ---- Phase 2: C_row += alpha * A[i][k] * B[k][:], k = 0 .. nk-1 ----
    mov     %r9, %rbp                # rbp = current row of B
    mov     %rdx, %rsi
    shr     $3, %rsi                 # rsi = k loop count (nk)
.Lk_loop:
    vbroadcastsd (%r13), %ymm5      # A[i][k] in every lane
    vmulpd  %ymm6, %ymm5, %ymm5     # ymm5 = alpha * A[i][k]

    mov     %r12, %r10               # walk the C row vector part
    mov     %rbp, %r11               # walk the B row vector part
    mov     %r14, %rax
    test    %rax, %rax
    jz      .Lu_tail
.Lu_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3     # B[k][j..j+3] * alpha*A[i][k]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate into C row
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    add     $32, %r11
    sub     $4, %rax
    jnz     .Lu_vec
.Lu_tail:
    lea     (%r12,%r14,8), %r10      # scalar tail of the C row
    lea     (%rbp,%r14,8), %r11      # scalar tail of the B row
    mov     %r15, %rax
    test    %rax, %rax
    jz      .Lu_done
.Lu_tail_loop:
    vmovsd  (%r10), %xmm2
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3     # low lane of ymm5 = alpha*A[i][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    add     $8, %r11
    sub     $1, %rax
    jnz     .Lu_tail_loop
.Lu_done:
    add     %rbx, %rbp               # advance to next row of B
    add     $8, %r13                 # advance to next element of A row
    sub     $1, %rsi
    jnz     .Lk_loop

    add     %rbx, %r12               # advance to next row of C
    sub     $1, %rdi                 # (r13 is already at the next A row:
    jnz     .Lrow_loop               #  r13 += nk*8 happened in the k-loop)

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

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI:
#   ni   -> rdi
#   nj   -> rsi
#   nk   -> rdx
#   alpha-> xmm0
#   beta -> xmm1
#   C    -> rcx
#   A    -> r8
#   B    -> r9
#
# Computes, row-by-row of C:
#   C[i][j] = beta * C[i][j]
#           + sum_k alpha * A[i][k] * B[k][j]

    .text
    .globl gemm
    .p2align 4
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp

    # Spill alpha / beta and a scratch slot for broadcasting
    vmovsd  %xmm0, (%rsp)          # alpha
    vmovsd  %xmm1, 8(%rsp)         # beta

    mov     %rdi, %rbx             # rbx = ni (row counter)
    mov     %rsi, %r12             # r12 = nj
    mov     %rdx, %r13             # r13 = nk
    mov     %rcx, %r14             # r14 = C (current row pointer)
    mov     %r8,  %r15             # r15 = A (current row pointer)
                                   # r9  = B (base)

.Lrow_loop:
    # ---------------------------------------------------------------
    # C[i][j] *= beta   for all j
    # ---------------------------------------------------------------
    vbroadcastsd 8(%rsp), %ymm15   # ymm15 = beta (all lanes)
    mov     %r14, %rax             # rax = C row pointer
    mov     %r12, %rdx             # rdx = remaining count (nj)

.Lbscale_ymm:
    cmp     $4, %rdx
    jb      .Lbscale_scalar
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %rdx
    jmp     .Lbscale_ymm

.Lbscale_scalar:
    test    %rdx, %rdx
    jz      .Laccum
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rdx
    jmp     .Lbscale_scalar

    # ---------------------------------------------------------------
    # C[i][j] += alpha * A[i][k] * B[k][j]
    # ---------------------------------------------------------------
.Laccum:
    xor     %rdx, %rdx             # rdx = k

.Lk_loop:
    cmp     %r13, %rdx
    jge     .Lrow_end

    # a_val = alpha * A[i][k], broadcast to all lanes of ymm0
    vmovsd  (%r15,%rdx,8), %xmm0
    vmulsd  (%rsp), %xmm0, %xmm0   # * alpha
    vmovsd  %xmm0, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm0

    # r11 = &B[k][0] = B + k * nj
    mov     %rdx, %rax
    imul    %r12, %rax
    lea     (%r9,%rax,8), %r11

    mov     %r14, %rbp             # rbp = &C[i][0]
    mov     %r12, %rsi             # rsi = remaining count

.Lj_ymm8:
    cmp     $8, %rsi
    jb      .Lj_ymm4

    vmovupd (%rbp), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)
    add     $32, %rbp
    add     $32, %r11

    vmovupd (%rbp), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)
    add     $32, %rbp
    add     $32, %r11

    vmovupd (%rbp), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)
    add     $32, %rbp
    add     $32, %r11

    vmovupd (%rbp), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)
    add     $32, %rbp
    add     $32, %r11

    sub     $16, %rsi              # 4 blocks x 4 doubles = 16 per iteration
    jmp     .Lj_ymm8

.Lj_ymm4:
    cmp     $4, %rsi
    jb      .Lj_xmm2

    vmovupd (%rbp), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)
    add     $32, %rbp
    add     $32, %r11

    sub     $4, %rsi

.Lj_xmm2:
    cmp     $2, %rsi
    jb      .Lj_scalar

    vmovupd (%rbp), %xmm1
    vmovupd (%r11), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (%rbp)
    add     $16, %rbp
    add     $16, %r11

    sub     $2, %rsi

.Lj_scalar:
    test    %rsi, %rsi
    jz      .Lk_next

    vmovsd  (%rbp), %xmm1
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp)
    add     $8, %rbp
    add     $8, %r11

.Lk_next:
    inc     %rdx
    jmp     .Lk_loop

.Lrow_end:
    # advance A row pointer by nk doubles, C row pointer by nj doubles
    mov     %r13, %rax
    shl     $3, %rax
    add     %rax, %r15

    mov     %r12, %rax
    shl     $3, %rax
    add     %rax, %r14

    dec     %rbx
    jnz     .Lrow_loop

    vzeroupper
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

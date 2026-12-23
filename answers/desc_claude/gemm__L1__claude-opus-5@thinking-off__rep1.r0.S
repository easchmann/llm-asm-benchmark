    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Trivial exits
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14      # alpha
    vbroadcastsd %xmm1, %ymm15      # beta

    mov     %rsi, %r10              # r10 = nj
    mov     %rdx, %r11              # r11 = nk

    # byte strides
    mov     %rsi, %r12
    shl     $3, %r12                # r12 = nj*8  (C row stride, B row stride)
    mov     %rdx, %r13
    shl     $3, %r13                # r13 = nk*8  (A row stride)

    mov     %rdi, %r14              # r14 = ni (row counter)
    mov     %rcx, %rbx              # rbx = C row pointer
    mov     %r8,  %r15              # r15 = A row pointer

.Lrow_loop:
    # ---- Phase 1: C[i][*] *= beta ----
    xor     %rax, %rax              # j = 0
    mov     %r10, %rdi
    and     $-4, %rdi               # nj rounded down to multiple of 4
    cmp     $0, %rdi
    je      .Lbeta_tail
.Lbeta_v:
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lbeta_v
.Lbeta_tail:
    cmp     %r10, %rax
    jae     .Lbeta_end
.Lbeta_s:
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    add     $1, %rax
    cmp     %r10, %rax
    jb      .Lbeta_s
.Lbeta_end:

    # ---- Phase 2: for k: C[i][*] += alpha*A[i][k]*B[k][*] ----
    test    %r11, %r11
    jle     .Lrow_next

    mov     %r9, %rcx               # B row pointer (k = 0)
    xor     %rdx, %rdx              # k = 0

.Lk_loop:
    vbroadcastsd (%r15,%rdx,8), %ymm13      # A[i][k]
    vmulpd  %ymm14, %ymm13, %ymm13          # alpha * A[i][k]

    xor     %rax, %rax                      # j = 0
    mov     %r10, %rdi
    and     $-16, %rdi
    je      .Lk_v4_pre

.Lk_v16:
    vmovupd (%rbx,%rax,8),    %ymm0
    vmovupd 32(%rbx,%rax,8),  %ymm1
    vmovupd 64(%rbx,%rax,8),  %ymm2
    vmovupd 96(%rbx,%rax,8),  %ymm3
    vmovupd (%rcx,%rax,8),    %ymm4
    vmovupd 32(%rcx,%rax,8),  %ymm5
    vmovupd 64(%rcx,%rax,8),  %ymm6
    vmovupd 96(%rcx,%rax,8),  %ymm7
    vmulpd  %ymm13, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm5, %ymm5
    vmulpd  %ymm13, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    vmovupd %ymm2, 64(%rbx,%rax,8)
    vmovupd %ymm3, 96(%rbx,%rax,8)
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Lk_v16

.Lk_v4_pre:
    mov     %r10, %rdi
    and     $-4, %rdi
    cmp     %rdi, %rax
    jae     .Lk_tail
.Lk_v4:
    vmovupd (%rbx,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd  %ymm13, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lk_v4

.Lk_tail:
    cmp     %r10, %rax
    jae     .Lk_end
.Lk_s:
    vmovsd  (%rbx,%rax,8), %xmm0
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    add     $1, %rax
    cmp     %r10, %rax
    jb      .Lk_s
.Lk_end:

    add     %r12, %rcx              # B += nj*8 (next k row)
    add     $1, %rdx
    cmp     %r11, %rdx
    jb      .Lk_loop

.Lrow_next:
    add     %r12, %rbx              # C += nj*8
    add     %r13, %r15              # A += nk*8
    sub     $1, %r14
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits

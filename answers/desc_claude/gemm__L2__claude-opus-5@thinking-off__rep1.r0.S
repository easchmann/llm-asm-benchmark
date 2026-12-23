    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # alpha (vector)
    vbroadcastsd %xmm1, %ymm15          # beta  (vector)
    vmovapd %xmm1, %xmm13               # beta  (scalar, low lane)

    # Trivial exits guarded by ni>=1, nj>=1, nk>=1 (per contract)

    mov     %rdi, %r10                  # i counter (rows remaining)
    mov     %rcx, %r11                  # C row pointer
    mov     %r8,  %rbx                  # A row pointer

    # byte stride of a row of C / B = nj*8
    mov     %rsi, %r12
    shl     $3, %r12                    # r12 = nj*8

.Lrow_loop:
    # ---- Phase 1: C[i][*] *= beta ----
    xor     %r13, %r13                  # j = 0
    mov     %rsi, %r14
    and     $-4, %r14                   # nj rounded down to multiple of 4
    cmp     $0, %r14
    je      .Lscale_tail

.Lscale_vec:
    vmulpd  (%r11,%r13,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    add     $4, %r13
    cmp     %r14, %r13
    jb      .Lscale_vec

.Lscale_tail:
    cmp     %rsi, %r13
    jae     .Lscale_done
.Lscale_tail_loop:
    vmovsd  (%r11,%r13,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r13,8)
    inc     %r13
    cmp     %rsi, %r13
    jb      .Lscale_tail_loop
.Lscale_done:

    # ---- Phase 2: for k in 0..nk-1: C[i][*] += (alpha*A[i][k]) * B[k][*] ----
    mov     %rdx, %r15                  # k counter
    mov     %r9,  %rax                  # B row pointer (B + k*nj)
    xor     %rcx, %rcx                  # k index for A

.Lk_loop:
    vmovsd  (%rbx,%rcx,8), %xmm0        # A[i][k]
    vmulsd  %xmm14, %xmm0, %xmm0        # alpha*A[i][k]  (low lane of ymm14 = alpha)
    vbroadcastsd %xmm0, %ymm12          # scalar vector
    vmovapd %xmm0, %xmm11               # scalar scalar

    xor     %r13, %r13                  # j = 0
    cmp     $0, %r14
    je      .Lk_tail

.Lk_vec:
    vmulpd  (%rax,%r13,8), %ymm12, %ymm1
    vaddpd  (%r11,%r13,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r13,8)
    add     $4, %r13
    cmp     %r14, %r13
    jb      .Lk_vec

.Lk_tail:
    cmp     %rsi, %r13
    jae     .Lk_done
.Lk_tail_loop:
    vmovsd  (%rax,%r13,8), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  (%r11,%r13,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r13,8)
    inc     %r13
    cmp     %rsi, %r13
    jb      .Lk_tail_loop
.Lk_done:

    add     %r12, %rax                  # B += nj (next row of B)
    inc     %rcx
    dec     %r15
    jnz     .Lk_loop

    # ---- next row ----
    add     %r12, %r11                  # C += nj
    lea     (%rbx,%rdx,8), %rbx         # A += nk
    dec     %r10
    jnz     .Lrow_loop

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

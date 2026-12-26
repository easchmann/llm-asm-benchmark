# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = beta*C[i][j] + sum_k alpha*A[i][k]*B[k][j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512), no external calls.

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp                # realign stack; three spill slots

    # ---- relocate arguments (src, dst order) ----
    # %rdi=ni %rsi=nj %rdx=nk %xmm0=alpha %xmm1=beta %rcx=C %r8=A %r9=B
    mov     %rcx, (%rsp)             # save C base pointer
    mov     %r8, 8(%rsp)             # save A base pointer
    mov     %r9, %rbp                # %rbp = B base pointer (never moves)

    mov     %rdi, %r12               # %r12 = ni
    mov     %rsi, %r13               # %r13 = nj
    mov     %rdx, %r14               # %r14 = nk

    vbroadcastsd %xmm0, %ymm15       # %ymm15 = alpha in all 4 lanes
    vbroadcastsd %xmm1, %ymm14       # %ymm14 = beta in all 4 lanes

    # ---- derived strides / bounds ----
    mov     %r14, %rdi
    lea     (,%r14,8), %rdi          # %rdi = 8*nk (A row stride in bytes)
    mov     %r13, %r8
    lea     (,%r13,8), %r8           # %r8  = 8*nj (B and C row stride in bytes)
    mov     %r13, %r9
    and     $-4, %r9                 # %r9  = nj & ~3 (start index of scalar tail)
    mov     %r9, %rdx
    lea     (,%r9,8), %rdx           # %rdx = (nj & ~3)*8 (vector portion in bytes)

# ================= PHASE 1: C[i][j] *= beta =================
    mov     (%rsp), %rbx             # %rbx = current C row pointer
    xor     %r10d, %r10d             # i = 0
.Lscale_i:
    xor     %esi, %esi               # byte offset j = 0
.Lscale_vec:
    cmp     %rdx, %rsi               # offset vs vector limit
    jae     .Lscale_tail
    vmovupd (%rbx,%rsi), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rsi)
    add     $32, %rsi
    jmp     .Lscale_vec
.Lscale_tail:
    mov     %r9, %rcx                # %rcx = tail element index
.Lscale_tail_loop:
    cmp     %r13, %rcx
    jae     .Lscale_next_i
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx,8)
    inc     %rcx
    jmp     .Lscale_tail_loop
.Lscale_next_i:
    add     %r8, %rbx                # next C row
    inc     %r10
    cmp     %r12, %r10
    jb      .Lscale_i

# ================= PHASE 2: C += alpha * A * B =================
    mov     (%rsp), %rbx             # %rbx = current C row pointer (restart)
    mov     8(%rsp), %r15            # %r15 = current A row pointer
    xor     %r10d, %r10d             # i = 0
.Lacc_i:
    mov     %rbp, %rax               # %rax = B row k pointer, starts at B base
    xor     %r11d, %r11d             # k = 0
.Lacc_k:
    # prefactor p = alpha * A[i][k]
    vmulsd  (%r15,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm13       # broadcast p to all 4 lanes

    xor     %esi, %esi               # byte offset j = 0
.Lacc_vec:
    cmp     %rdx, %rsi
    jae     .Lacc_tail
    vmovupd (%rbx,%rsi), %ymm3       # C block
    vmulpd  (%rax,%rsi), %ymm13, %ymm4   # p * B block
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rsi)
    add     $32, %rsi
    jmp     .Lacc_vec
.Lacc_tail:
    mov     %r9, %rcx                # %rcx = tail element index
.Lacc_tail_loop:
    cmp     %r13, %rcx
    jae     .Lacc_next_k
    vmulsd  (%rax,%rcx,8), %xmm2, %xmm3   # p * B[k][j]
    vaddsd  (%rbx,%rcx,8), %xmm3, %xmm3   # + C[i][j]
    vmovsd  %xmm3, (%rbx,%rcx,8)
    inc     %rcx
    jmp     .Lacc_tail_loop
.Lacc_next_k:
    add     %r8, %rax                # next B row
    inc     %r11
    cmp     %r14, %r11
    jb      .Lacc_k
.Lacc_next_i:
    add     %rdi, %r15               # next A row
    add     %r8, %rbx                # next C row
    inc     %r10
    cmp     %r12, %r10
    jb      .Lacc_i

# ================= epilogue =================
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm

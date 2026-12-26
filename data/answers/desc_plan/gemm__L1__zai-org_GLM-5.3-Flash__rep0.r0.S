# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] = beta*C[i][j] + sum_k alpha*A[i][k]*B[k][j]
#
# AT&T syntax, System V AMD64, GNU assembler. Uses AVX/AVX2 (no AVX-512).

    .text
    .globl gemm
gemm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 24                 # realign stack; three spill slots

    # ---- relocate arguments ----
    # rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
    mov     [rsp], rcx              # save C base pointer
    mov     [rsp+8], r8             # save A base pointer
    mov     rbp, r9                 # rbp = B base pointer (never moves)

    mov     r12, rdi                # r12 = ni
    mov     r13, rsi                # r13 = nj
    mov     r14, rdx                # r14 = nk

    vbroadcastsd ymm15, xmm0       # ymm15 = alpha in all lanes
    vbroadcastsd ymm14, xmm1       # ymm14 = beta  in all lanes

    # ---- derived strides / bounds ----
    lea     rdi, [r14*8]            # rdi = 8*nk   (A row stride in bytes)
    lea     r8, [r13*8]             # r8  = 8*nj   (B and C row stride in bytes)
    mov     r9, r13
    and     r9, -4                  # r9  = nj & ~3 (start index of scalar tail)
    lea     rdx, [r9*8]             # rdx = (nj & ~3)*8 (vector portion in bytes)

# ================= PHASE 1: C[i][j] *= beta =================
    mov     rbx, [rsp]              # rbx = current C row pointer
    xor     r10d, r10d              # i = 0
.Lscale_i:
    xor     esi, esi                # byte offset j = 0
.Lscale_vec:
    cmp     rsi, rdx
    jae     .Lscale_tail
    vmovupd ymm2, [rbx+rsi]
    vmulpd  ymm2, ymm2, ymm14
    vmovupd [rbx+rsi], ymm2
    add     rsi, 32
    jmp     .Lscale_vec
.Lscale_tail:
    mov     rcx, r9                 # rcx = tail element index
.Lscale_tail_loop:
    cmp     rcx, r13
    jae     .Lscale_next_i
    vmovsd  xmm2, [rbx+rcx*8]
    vmulsd  xmm2, xmm2, xmm1
    vmovsd  [rbx+rcx*8], xmm2
    inc     rcx
    jmp     .Lscale_tail_loop
.Lscale_next_i:
    add     rbx, r8                 # next C row
    inc     r10
    cmp     r10, r12
    jb      .Lscale_i

# ================= PHASE 2: C += alpha * A * B =================
    mov     rbx, [rsp]              # rbx = current C row pointer (restart)
    mov     r15, [rsp+8]            # r15 = current A row pointer
    xor     r10d, r10d              # i = 0
.Lacc_i:
    mov     rax, rbp                # rax = B row k pointer, starts at B base
    xor     r11d, r11d              # k = 0
.Lacc_k:
    # prefactor p = alpha * A[i][k]
    vmulsd  xmm2, xmm0, [r15+r11*8]
    vbroadcastsd ymm13, xmm2        # broadcast p to all lanes

    xor     esi, esi                # byte offset j = 0
.Lacc_vec:
    cmp     rsi, rdx
    jae     .Lacc_tail
    vmovupd ymm3, [rbx+rsi]         # C block
    vmulpd  ymm4, ymm13, [rax+rsi]  # p * B block
    vaddpd  ymm3, ymm3, ymm4
    vmovupd [rbx+rsi], ymm3
    add     rsi, 32
    jmp     .Lacc_vec
.Lacc_tail:
    mov     rcx, r9                 # rcx = tail element index
.Lacc_tail_loop:
    cmp     rcx, r13
    jae     .Lacc_next_k
    vmulsd  xmm3, xmm2, [rax+rcx*8]     # p * B[k][j]
    vaddsd  xmm3, xmm3, [rbx+rcx*8]     # + C[i][j]
    vmovsd  [rbx+rcx*8], xmm3
    inc     rcx
    jmp     .Lacc_tail_loop
.Lacc_next_k:
    add     rax, r8                 # next B row
    inc     r11
    cmp     r11, r14
    jb      .Lacc_k
.Lacc_next_i:
    add     r15, rdi                # next A row
    add     rbx, r8                 # next C row
    inc     r10
    cmp     r10, r12
    jb      .Lacc_i

    # ---- epilogue ----
    add     rsp, 24
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

# gemm: C = beta*C + alpha*A*B, row-major, double precision
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C,
#           const double *A, const double *B)
#
# System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#           rcx=C, r8=A, r9=B
#
# For each row i of C the row is first scaled by beta, then for each k
# the scalar s = alpha*A[i][k] is broadcast and an axpy over the k-th
# row of B is added into the C row.  Rounding order matches the scalar
# reference exactly: mul-then-add per k, beta pass done first.
# AVX/AVX2 only, no FMA, no AVX-512, no calls.
#
# Register map:
#   rbx = C base pointer
#   r12 = current C row pointer
#   r13 = current A row pointer
#   rbp = byte offset within current C/B row
#   r10 = row length in bytes (nj*8)
#   r15 = nj*8 (row stride of B and C)
#   r14 = nk (row count of B; A row stride is r14*8 bytes)
#   rdi = remaining row count
#   rcx = k loop counter
#   rax = B row base for current k
#   r11, rsi, rdx = scratch

    .text
    .globl gemm
gemm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    mov     rbx, rcx
    mov     r14, rdx
    imul    r15, rsi, 8
    vbroadcastsd ymm3, xmm1
    mov     r12, rbx
    mov     r13, r8

# ------------------- row loop -------------------
.Lrow_loop:
    mov     r10, r15
    xor     rbp, rbp

# --- phase 1: scale C row by beta, 4 doubles per iteration ---
.Lscale_vec:
    lea     r11, [rbp+32]
    cmp     r11, r10
    ja      .Lscale_tail
    vmovups ymm6, [r12+rbp]
    vmulpd  ymm6, ymm6, ymm3
    vmovups [r12+rbp], ymm6
    add     rbp, 32
    jmp     .Lscale_vec

# --- remaining 0-3 doubles handled scalar ---
.Lscale_tail:
    cmp     rbp, r10
    jae     .Lscale_done
    vmovsd  xmm6, [r12+rbp]
    vmulsd  xmm6, xmm6, xmm1
    vmovsd  [r12+rbp], xmm6
    add     rbp, 8
    jmp     .Lscale_tail

.Lscale_done:
    xor     ecx, ecx

# --- phase 2: k loop over A row and B rows ---
.Lk_loop:
    cmp     rcx, r14
    jae     .Lnext_row

    vmovsd  xmm4, [r13+rcx*8]
    vmulsd  xmm4, xmm4, xmm0
    vbroadcastsd ymm5, xmm4

    imul    rax, rcx, r15
    add     rax, r9

    xor     rbp, rbp

# --- accumulate 4 doubles per iteration ---
.Lacc_vec:
    lea     r11, [rbp+32]
    cmp     r11, r10
    ja      .Lacc_tail
    vmovups ymm7, [rax+rbp]
    vmulpd  ymm8, ymm5, ymm7
    vmovups ymm6, [r12+rbp]
    vaddpd  ymm6, ymm6, ymm8
    vmovups [r12+rbp], ymm6
    add     rbp, 32
    jmp     .Lacc_vec

# --- remaining 0-3 doubles handled scalar ---
.Lacc_tail:
    cmp     rbp, r10
    jae     .Lk_next
    vmovsd  xmm7, [rax+rbp]
    vmulsd  xmm7, xmm7, xmm5
    vmovsd  xmm6, [r12+rbp]
    vaddsd  xmm6, xmm6, xmm7
    vmovsd  [r12+rbp], xmm6
    add     rbp, 8
    jmp     .Lacc_tail

.Lk_next:
    add     rcx, 1
    jmp     .Lk_loop

.Lnext_row:
    add     r12, r15
    lea     r13, [r13+r14*8]
    dec     rdi
    jnz     .Lrow_loop

    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

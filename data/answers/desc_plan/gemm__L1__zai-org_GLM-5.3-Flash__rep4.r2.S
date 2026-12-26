# gemm: C = beta*C + alpha*A*B, row-major, double precision
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C,
#           const double *A, const double *B)
#
# System V: %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta,
#           %rcx=C, %r8=A, %r9=B
#
# For each row i of C the row is first scaled by beta, then for each k
# the scalar s = alpha*A[i][k] is broadcast and an axpy over the k-th
# row of B is added into the C row.  Rounding order matches the scalar
# reference exactly: mul-then-add per k, beta pass done first.
# AVX/AVX2 only, no FMA, no AVX-512, no calls.
#
# Register map:
#   %rbx = C base pointer
#   %r12 = current C row pointer
#   %r13 = current A row pointer
#   %rbp = byte offset within current C/B row
#   %r10 = row length in bytes (nj*8)
#   %r15 = nj*8 (row stride of B and C)
#   %r14 = nk (row count of B; A row stride is %r14*8 bytes)
#   %rdi = remaining row count
#   %rcx = k loop counter
#   %rax = B row base for current k
#   %r11, %rsi, %rdx = scratch

    .text
    .globl gemm
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rcx, %rbx          # save C base (clobbered arg register)
    mov     %rdx, %r14          # nk
    imul    $8, %rsi, %r15      # r15 = nj*8 (byte row stride of B and C)
    vbroadcastsd %xmm1, %ymm3   # beta broadcast for the scaling pass
    mov     %rbx, %r12          # r12 = C base
    mov     %r8, %r13           # r13 = A base

# ------------------- row loop -------------------
.Lrow_loop:
    mov     %r15, %r10          # r10 = row length in bytes (nj*8)
    xor     %rbp, %rbp

# --- phase 1: scale C row by beta, 4 doubles per iteration ---
.Lscale_vec:
    lea     32(%rbp), %r11
    cmp     %r10, %r11
    ja      .Lscale_tail
    vmovups (%r12,%rbp), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    vmovups %ymm6, (%r12,%rbp)
    add     $32, %rbp
    jmp     .Lscale_vec

# --- remaining 0-3 doubles handled scalar ---
.Lscale_tail:
    cmp     %r10, %rbp
    jae     .Lscale_done
    vmovsd  (%r12,%rbp), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12,%rbp)
    add     $8, %rbp
    jmp     .Lscale_tail

.Lscale_done:
    xor     %ecx, %ecx

# --- phase 2: k loop over A row and B rows ---
.Lk_loop:
    cmp     %r14, %rcx
    jae     .Lnext_row

    vmovsd  (%r13,%rcx,8), %xmm4    # A[i][k]
    vmulsd  %xmm0, %xmm4, %xmm4     # s = alpha * A[i][k]
    vbroadcastsd %xmm4, %ymm5       # s in all four lanes (lane 0 = scalar)

    imul    %r15, %rcx, %rax
    add     %r9, %rax               # rax = &B[k][0]

    xor     %rbp, %rbp

# --- accumulate 4 doubles per iteration ---
.Lacc_vec:
    lea     32(%rbp), %r11
    cmp     %r10, %r11
    ja      .Lacc_tail
    vmovups (%rax,%rbp), %ymm7       # B[k][j..j+3]
    vmulpd  %ymm5, %ymm7, %ymm8      # s * B
    vmovups (%r12,%rbp), %ymm6       # C[i][j..j+3]
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovups %ymm6, (%r12,%rbp)
    add     $32, %rbp
    jmp     .Lacc_vec

# --- remaining 0-3 doubles handled scalar ---
.Lacc_tail:
    cmp     %r10, %rbp
    jae     .Lk_next
    vmovsd  (%rax,%rbp), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7      # s * B[k][j]
    vmovsd  (%r12,%rbp), %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12,%rbp)
    add     $8, %rbp
    jmp     .Lacc_tail

.Lk_next:
    add     $1, %rcx
    jmp     .Lk_loop

.Lnext_row:
    add     %r15, %r12              # advance to next C row
    lea     (%r13,%r14,8), %r13     # advance to next A row (stride nk*8)
    dec     %rdi
    jnz     .Lrow_loop

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

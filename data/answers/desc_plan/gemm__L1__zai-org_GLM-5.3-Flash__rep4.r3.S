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
#
# The previous version used "vbroadcastsd %xmm, %ymm" (a register-source
# broadcast), which is an AVX2-only instruction and raised SIGILL where
# only AVX/SSE is available.  This version is pure SSE2 (guaranteed on
# every x86-64 CPU): 2-wide mulpd/addpd bodies plus scalar tails.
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
#   %r11 = scratch
#   %xmm0 = alpha, %xmm1 = beta, %xmm2 = beta splat,
#   %xmm4 = alpha*A[i][k], %xmm5 = s splat, %xmm6/%xmm7/%xmm8 = temps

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

    mov     %rcx, %rbx          # C base pointer (clobbered arg register)
    mov     %rdx, %r14          # nk
    imul    $8, %rsi, %r15      # r15 = nj*8 (byte row stride of B and C)
    mov     %rbx, %r12          # r12 = C base
    mov     %r8, %r13           # r13 = A base
    movapd  %xmm1, %xmm2
    shufpd  $0, %xmm2, %xmm2    # beta in both lanes of xmm2

# ------------------- row loop -------------------
.Lrow_loop:
    mov     %r15, %r10          # r10 = row length in bytes (nj*8)
    xor     %rbp, %rbp

# --- phase 1: scale C row by beta, 2 doubles per iteration ---
.Lscale_vec:
    lea     16(%rbp), %r11
    cmp     %r10, %r11
    ja      .Lscale_tail
    movupd  (%r12,%rbp), %xmm6
    mulpd   %xmm2, %xmm6
    movupd  %xmm6, (%r12,%rbp)
    add     $16, %rbp
    jmp     .Lscale_vec

# --- remaining 0-1 doubles handled scalar ---
.Lscale_tail:
    cmp     %r10, %rbp
    jae     .Lscale_done
    movsd   (%r12,%rbp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%r12,%rbp)
    add     $8, %rbp
    jmp     .Lscale_tail

.Lscale_done:
    xor     %ecx, %ecx

# --- phase 2: k loop over A row and B rows ---
.Lk_loop:
    cmp     %r14, %rcx
    jae     .Lnext_row

    movsd   (%r13,%rcx,8), %xmm4    # A[i][k]
    mulsd   %xmm0, %xmm4            # s = alpha * A[i][k]
    movapd  %xmm4, %xmm5
    shufpd  $0, %xmm5, %xmm5        # s in both lanes (lane 0 = scalar)

    imul    %r15, %rcx, %rax
    add     %r9, %rax               # rax = &B[k][0]

    xor     %rbp, %rbp

# --- accumulate 2 doubles per iteration ---
.Lacc_vec:
    lea     16(%rbp), %r11
    cmp     %r10, %r11
    ja      .Lacc_tail
    movupd  (%rax,%rbp), %xmm7      # B[k][j..j+1]
    mulpd   %xmm5, %xmm7            # s * B
    movupd  (%r12,%rbp), %xmm6      # C[i][j..j+1]
    addpd   %xmm7, %xmm6
    movupd  %xmm6, (%r12,%rbp)
    add     $16, %rbp
    jmp     .Lacc_vec

# --- remaining 0-1 doubles handled scalar ---
.Lacc_tail:
    cmp     %r10, %rbp
    jae     .Lk_next
    movsd   (%rax,%rbp), %xmm7
    mulsd   %xmm5, %xmm7            # s * B[k][j]
    movsd   (%r12,%rbp), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r12,%rbp)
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

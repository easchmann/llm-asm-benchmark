# =============================================================================
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   C[i][j] = beta * C[i][j] + sum_{k=0}^{nk-1} alpha * A[i][k] * B[k][j]
#
# Row-major double precision.  For every matrix element the exact operation
# sequence of the reference loop nest is preserved (multiply beta*C first,
# then add (alpha*A[i][k])*B[k][j] for k = 0..nk-1 in order), so the result
# is bit-identical to a plain scalar implementation.
#
# System V AMD64 argument map:
#   %rdi = ni   %rsi = nj   %rdx = nk
#   %xmm0 = alpha   %xmm1 = beta
#   %rcx = C     %r8 = A     %r9 = B
#
# Strategy: one C row per outer iteration.  Within a row, walk the columns
# in blocks of up to 16 doubles (4 x ymm).  A block is loaded once,
# multiplied by beta, then updated in registers for every k with
#     acc += (alpha * A[i][k]) * B[k][j...]
# and stored back when the k loop is done.
# =============================================================================

    .text
    .globl gemm
    .type gemm, @function
    .p2align 4
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %r9, %rbx                  # %rbx: base of B (constant)
    mov %r8, %r12                  # %r12: first element of the current A row
    vbroadcastsd %xmm1, %ymm1      # %ymm1 = {beta,beta,beta,beta}; %xmm1 keeps beta
    test %rdi, %rdi
    jz .Lexit

.Lrow_loop:                        # one matrix row per iteration
    lea (%rcx,%rsi,8), %r15        # %r15 = one past the end of this C row
    mov %rcx, %r14                 # %r14 = running column pointer
    mov %rbx, %r10
    sub %rcx, %r10                 # %r10 = B - (C row base); address of B[k][j]
                                   #   = corresponding C address + %r10 + k*nj*8

# ---------------- main block: 16 doubles (4 x ymm) ----------------
.Lblk16:
    lea 128(%r14), %rax
    cmp %r15, %rax
    ja .Lblk8
    vmovupd (%r14), %ymm3
    vmovupd 32(%r14), %ymm5
    vmovupd 64(%r14), %ymm7
    vmovupd 96(%r14), %ymm9
    vmulpd %ymm1, %ymm3, %ymm3     # beta * C
    vmulpd %ymm1, %ymm5, %ymm5
    vmulpd %ymm1, %ymm7, %ymm7
    vmulpd %ymm1, %ymm9, %ymm9
    mov %r12, %r8                  # A[i][0]
    mov %r14, %r9
    add %r10, %r9                  # B[0][j]
    mov %rdx, %r13                 # k counter
.p2align 4
.Lk16:
    vmulsd (%r8), %xmm0, %xmm2     # a = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%r9), %ymm2, %ymm4     # a * B[k][j .. j+3]
    vaddpd %ymm4, %ymm3, %ymm3
    vmulpd 32(%r9), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd 64(%r9), %ymm2, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7
    vmulpd 96(%r9), %ymm2, %ymm10
    vaddpd %ymm10, %ymm9, %ymm9
    addq $8, %r8                   # next A element
    lea (%r9,%rsi,8), %r9          # next B row
    dec %r13
    jnz .Lk16
    vmovupd %ymm3, (%r14)
    vmovupd %ymm5, 32(%r14)
    vmovupd %ymm7, 64(%r14)
    vmovupd %ymm9, 96(%r14)
    addq $128, %r14
    jmp .Lblk16

# ---------------- 8 doubles (2 x ymm) ----------------
.Lblk8:
    lea 64(%r14), %rax
    cmp %r15, %rax
    ja .Lblk4
    vmovupd (%r14), %ymm3
    vmovupd 32(%r14), %ymm5
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm1, %ymm5, %ymm5
    mov %r12, %r8
    mov %r14, %r9
    add %r10, %r9
    mov %rdx, %r13
.p2align 4
.Lk8:
    vmulsd (%r8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%r9), %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmulpd 32(%r9), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    addq $8, %r8
    lea (%r9,%rsi,8), %r9
    dec %r13
    jnz .Lk8
    vmovupd %ymm3, (%r14)
    vmovupd %ymm5, 32(%r14)
    addq $64, %r14
    jmp .Lblk8

# ---------------- 4 doubles (1 x ymm) ----------------
.Lblk4:
    lea 32(%r14), %rax
    cmp %r15, %rax
    ja .Lblk1
    vmovupd (%r14), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    mov %r12, %r8
    mov %r14, %r9
    add %r10, %r9
    mov %rdx, %r13
.p2align 4
.Lk4:
    vmulsd (%r8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%r9), %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $8, %r8
    lea (%r9,%rsi,8), %r9
    dec %r13
    jnz .Lk4
    vmovupd %ymm3, (%r14)
    addq $32, %r14
    jmp .Lblk4

# ---------------- scalar remainder (up to 3 doubles) ----------------
.Lblk1:
    cmp %r15, %r14
    jae .Lrow_done
    vmulsd (%r14), %xmm1, %xmm5    # c = beta * C[i][j]
    mov %r12, %r8
    mov %r14, %r9
    add %r10, %r9
    mov %rdx, %r13
.p2align 4
.Lk1:
    vmulsd (%r8), %xmm0, %xmm2     # a = alpha * A[i][k]
    vmulsd (%r9), %xmm2, %xmm6     # a * B[k][j]
    vaddsd %xmm6, %xmm5, %xmm5
    addq $8, %r8
    lea (%r9,%rsi,8), %r9
    dec %r13
    jnz .Lk1
    vmovsd %xmm5, (%r14)
    addq $8, %r14
    jmp .Lblk1

.Lrow_done:
    lea (%rcx,%rsi,8), %rcx        # advance to next C row
    lea (%r12,%rdx,8), %r12        # advance to next A row
    dec %rdi
    jnz .Lrow_loop
.Lexit:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits

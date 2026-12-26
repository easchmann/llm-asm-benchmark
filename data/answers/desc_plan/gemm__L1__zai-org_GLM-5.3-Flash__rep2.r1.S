# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i][j] <- beta*C[i][j], then C[i][j] += alpha*A[i][k]*B[k][j] for k = 0..nk-1
# Row-wise update; the inner j loops are axpys over contiguous memory
# (a C row and the B rows all have stride nj*8 bytes).
#
# SysV args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
#
# Register usage:
#   callee-saved:
#     r12 = ni countdown
#     rbp = nj
#     r13 = current C row base pointer
#     r14 = nj*8 (byte stride of a C row and of a B row)
#     r15 = current B row pointer (reset to B per row, advanced per k)
#     rbx = current A element pointer (A[i][k], walks forward monotonically)
#   scratch kept across rows:
#     r10 = nk
#     r9  = B base pointer (constant)
#   ymm0 = alpha broadcast (from xmm0), ymm1/xmm1 = beta (broadcast, low = scalar)
#   ymm2/xmm2 = alpha * A[i][k]
#   ymm3..ymm7 = data registers in the vector loops

    .text
    .globl gemm
    .type gemm, @function
    .p2align 4
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # ni
    mov %rsi, %rbp              # nj
    mov %rdx, %r10              # nk
    shl $3, %rsi
    mov %rsi, %r14              # nj*8 : C-row / B-row byte stride
    mov %rcx, %r13              # C
    mov %r8, %rbx               # A  (rbx walks: +8 per k, exactly one A row per
                                #  row of C, since the k loop advances it nk*8)
                                # B stays in r9 for the whole function

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast (xmm0 low double intact)
                                # xmm1 = beta, used directly in the scale pass

.Lrow:
    # ---------------- scale C row by beta (xmm1) ----------------
    mov %r13, %rdi              # pC = C row base
    mov %rbp, %rax
    mov %rax, %rcx
    shr $4, %rax                # vec = nj >> 4  (chunks of 16 doubles)
    and $15, %rcx               # tail = nj & 15

    test %rax, %rax
    jz .Lscale_scalar
    .p2align 4
.Lscale_vec:
    vmulpd (%rdi), %ymm1, %ymm4
    vmulpd 32(%rdi), %ymm1, %ymm5
    vmulpd 64(%rdi), %ymm1, %ymm6
    vmulpd 96(%rdi), %ymm1, %ymm7
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    vmovupd %ymm6, 64(%rdi)
    vmovupd %ymm7, 96(%rdi)
    add $128, %rdi
    dec %rax
    jnz .Lscale_vec

.Lscale_scalar:
    test %rcx, %rcx
    jz .Lkprep
.Lscale_scalar_loop:
    vmulsd (%rdi), %xmm1, %xmm3 # xmm3 = beta * C[i][j]
    vmovsd %xmm3, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lscale_scalar_loop

    # ---------------- k loop: nk rank-1 axpys ----------------
.Lkprep:
    mov %r10, %rdx              # nk countdown
    mov %r9, %r15               # reset B pointer to B base
.Lk:
    vmulsd (%rbx), %xmm0, %xmm2 # xmm2 = alpha (xmm0) * A[i][k]
    add $8, %rbx
    vbroadcastsd %xmm2, %ymm2   # ymm2 low double also = alpha*A[i][k]

    mov %r13, %rdi              # pC = C row base
    mov %r15, %rsi              # pB = B row base
    mov %rbp, %rax
    mov %rax, %rcx
    shr $4, %rax                # vec = nj >> 4
    and $15, %rcx               # tail = nj & 15

    test %rax, %rax
    jz .Laxpy_scalar
    .p2align 4
.Laxpy_vec:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd %ymm2, %ymm4, %ymm4  # (alpha*A[i][k]) * B[k][j..j+3]
    vmulpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm2, %ymm6, %ymm6
    vmulpd %ymm2, %ymm7, %ymm7
    vaddpd (%rdi), %ymm4, %ymm4 # + C[i][j..j+3]
    vaddpd 32(%rdi), %ymm5, %ymm5
    vaddpd 64(%rdi), %ymm6, %ymm6
    vaddpd 96(%rdi), %ymm7, %ymm7
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    vmovupd %ymm6, 64(%rdi)
    vmovupd %ymm7, 96(%rdi)
    add $128, %rdi
    add $128, %rsi
    dec %rax
    jnz .Laxpy_vec

.Laxpy_scalar:
    test %rcx, %rcx
    jz .Lk_next
.Laxpy_scalar_loop:
    vmulsd (%rsi), %xmm2, %xmm3 # (alpha*A[i][k]) * B[k][j]
    vaddsd (%rdi), %xmm3, %xmm3 # + C[i][j]
    vmovsd %xmm3, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Laxpy_scalar_loop

.Lk_next:
    add %r14, %r15              # next B row
    dec %rdx
    jnz .Lk

    # ---------------- end of row ----------------
    add %r14, %r13              # next C row
    dec %r12
    jnz .Lrow

    # rbx already sits at A + ni*nk*8 (the k loop consumed exactly one A row
    # per outer iteration), so no further adjustment is needed.

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemm, .-gemm

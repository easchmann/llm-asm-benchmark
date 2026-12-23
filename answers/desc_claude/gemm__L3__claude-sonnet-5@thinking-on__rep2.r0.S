# gemm.S
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C := beta*C + alpha*A*B
#
# SysV AMD64 argument mapping:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta

    .text
    .globl gemm
    .type gemm,@function
gemm:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = i-counter = ni
    mov  %rsi, %r13        # r13 = nj (constant)
    mov  %rdx, %r14        # r14 = nk (constant)
    mov  %r13, %r15
    shl  $3, %r15          # r15 = nj*8 (byte stride of one row of C/B)

    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha broadcast
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    test %r12, %r12
    jz   .Ldone

    # rcx = C row pointer (starts at C), advanced by nj*8 each outer iter
    # r8  = A row pointer (starts at A), advanced by nk*8 (implicitly via k-loop) each outer iter
    # r9  = B base pointer (constant)

.Louter:
    # ---- Step 1: scale C[i][0..nj-1] by beta ----
    mov  %rcx, %rsi        # moving pointer over current C row
    mov  %r13, %rax        # element counter = nj
.Lscale_vec:
    cmp  $4, %rax
    jl   .Lscale_tail
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi)
    add  $32, %rsi
    sub  $4, %rax
    jmp  .Lscale_vec
.Lscale_tail:
    test %rax, %rax
    jz   .Lscale_done
.Lscale_scalar:
    vmovsd (%rsi), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi)
    add  $8, %rsi
    dec  %rax
    jnz  .Lscale_scalar
.Lscale_done:

    # ---- Step 2: accumulate alpha * A[i][k] * B[k][:] into C row, for all k ----
    mov  %r9, %rbp          # Brow = B base (row 0)
    mov  %r14, %r10         # k counter = nk
.Lkloop:
    vmovsd (%r8), %xmm4         # A[i][k]
    vmulsd %xmm0, %xmm4, %xmm4  # temp = alpha * A[i][k]
    vbroadcastsd %xmm4, %ymm4   # broadcast temp across ymm4

    mov  %rcx, %rdi         # pointer into current C row
    mov  %rbp, %rdx         # pointer into current B row
    mov  %r13, %rax         # nj counter
.Linner_vec:
    cmp  $4, %rax
    jl   .Linner_tail
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rdi), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi)
    add  $32, %rdi
    add  $32, %rdx
    sub  $4, %rax
    jmp  .Linner_vec
.Linner_tail:
    test %rax, %rax
    jz   .Linner_done
.Linner_scalar:
    vmovsd (%rdx), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rdi), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi)
    add  $8, %rdi
    add  $8, %rdx
    dec  %rax
    jnz  .Linner_scalar
.Linner_done:

    add  $8, %r8            # advance A pointer to A[i][k+1]
    add  %r15, %rbp          # advance Brow to next row of B
    dec  %r10
    jnz  .Lkloop

    # after the k-loop, r8 has advanced by nk*8 total, i.e. now points
    # at the start of row i+1 of A automatically.
    add  %r15, %rcx         # advance Crow to next row of C

    dec  %r12
    jnz  .Louter

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret
    .size gemm, .-gemm

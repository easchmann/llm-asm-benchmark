# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 argument arrival:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta
#
# For each row i: scale C[i][:] by beta, then for k = 0..nk-1 accumulate
#   C[i][j] += (alpha * A[i*nk+k]) * B[k*nj+j].
# Uses 256-bit AVX (4 doubles/vector) main loops plus VEX scalar loops for
# the nj % 4 remainder. No FMA (not permitted), all accesses unaligned-safe.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # ---------------- one-time setup ----------------
    leaq    (,%rsi,8), %r10        # r10 = nj * 8 (row stride of C and B, bytes)
    imulq   %rsi, %rdi             # rdi = ni * nj
    leaq    (%rcx,%rdi,8), %rax    # rax = C end pointer (outer loop bound)
    vbroadcastsd %xmm0, %ymm4      # ymm4 = alpha in all 4 lanes (AVX2)
    vbroadcastsd %xmm1, %ymm5      # ymm5 = beta  in all 4 lanes (AVX2)
    vmovapd %xmm1, %xmm6           # xmm6 = scalar beta (never written as ymm6)

    # ---------------- outer loop over rows i ----------------
.Lrow_test:
    cmpq    %rax, %rcx             # while (C row pointer < C end)
    jae     .Ldone

    leaq    (%rcx,%r10), %rbx      # rbx = end of current C row
    leaq    -32(%rbx), %r13        # r13 = last in-bounds vector start
    leaq    (%r8,%rdx,8), %r12     # r12 = end of current A row
    movq    %r9, %rsi              # rsi = B row pointer (restart at row 0 of B)

    # ---- pass 1: C[i][:] *= beta ----
    movq    %rcx, %rdi
.Lscale_vec:
    cmpq    %r13, %rdi             # while at least 4 doubles remain
    ja      .Lscale_tail
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    jmp     .Lscale_vec
.Lscale_tail:
    cmpq    %rbx, %rdi             # 0..3 leftover elements
    jae     .Lk_test
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    jmp     .Lscale_tail

    # ---- pass 2: for k, C[i][:] += (alpha*A[i][k]) * B[k][:] ----
.Lk_test:
    cmpq    %r12, %r8              # while (A element pointer < A row end)
    jae     .Lrow_next
    vbroadcastsd (%r8), %ymm3      # all lanes = A[i*nk+k]              (AVX)
    vmulpd  %ymm4, %ymm3, %ymm3    # all lanes = alpha * A[i*nk+k]
    movq    %rcx, %rdi             # rdi walks the C row
    movq    %rsi, %r11             # r11 walks the B row in lockstep
.Lj_vec:
    cmpq    %r13, %rdi
    ja      .Lj_tail
    vmovupd (%rdi), %ymm0          # 4 C values
    vmovupd (%r11), %ymm1          # 4 B values
    vmulpd  %ymm3, %ymm1, %ymm1    # (alpha*A[i][k]) * B[k][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    addq    $32, %r11
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rbx, %rdi
    jae     .Lk_next
    vmovsd  (%rdi), %xmm0
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2    # low lane of ymm3 = alpha*A[i][k]
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %r11
    jmp     .Lj_tail
.Lk_next:
    addq    $8, %r8                # next A element (linear sweep of A)
    addq    %r10, %rsi             # next B row
    jmp     .Lk_test

.Lrow_next:
    addq    %r10, %rcx             # next C row
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits

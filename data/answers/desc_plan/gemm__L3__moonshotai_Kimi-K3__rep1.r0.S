# gemm.S  --  x86-64, GNU as, AT&T syntax, System V AMD64 ABI
#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes, in-place on C:
#     C(i,j) = beta*C(i,j) + alpha * sum_k A(i,k)*B(k,j)
# All matrices row-major; A is ni x nk, B is nk x nj, C is ni x nj.
#
# Argument locations:
#   %rdi = ni, %rsi = nj, %rdx = nk
#   %xmm0 = alpha, %xmm1 = beta
#   %rcx = C, %r8 = A, %r9 = B
#
# Register use after prologue:
#   %rbx = j (column index)          %rbp = nj & -4  (vector column bound)
#   %r12 = &C[i][0]                  %r13 = k        (inner loop counter)
#   %r14 = 8*nj (B/C row stride)     %r15 = 8*nk     (A row stride)
#   %rax = i                         %r10 = walking &B[k][j]
#   %r11 = &A[i][0]
#   %ymm8 = alpha x4, %ymm9 = beta x4
#   %ymm4 = accumulator, %ymm5 = broadcast A / temp, %ymm6 = B vector,
#   %ymm7 = C vector / temp

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm8           # alpha replicated in 4 lanes
    vbroadcastsd %xmm1, %ymm9           # beta  replicated in 4 lanes

    movq    %rsi, %r14
    shlq    $3, %r14                    # r14 = 8*nj  (bytes per B/C row)
    movq    %rdx, %r15
    shlq    $3, %r15                    # r15 = 8*nk  (bytes per A row)
    movq    %rsi, %rbp
    andq    $-4, %rbp                   # rbp = nj & -4 (end of vector range)

    movq    %r8,  %r11                  # r11 = &A[0][0], walks by 8*nk
    movq    %rcx, %r12                  # r12 = &C[0][0], walks by 8*nj
    xorl    %eax, %eax                  # i = 0

# ---------------- row loop: for i in [0, ni) ----------------
.Li_loop:
    cmpq    %rdi, %rax
    jge     .Li_done
    xorl    %ebx, %ebx                  # j = 0

# ------- vector column loop: 4 columns per iteration -------
.Ljv_loop:
    cmpq    %rbp, %rbx                  # j < (nj & -4) ?
    jge     .Ljv_done
    vxorpd  %ymm4, %ymm4, %ymm4         # accumulator = 0
    leaq    (%r9,%rbx,8), %r10          # r10 = &B[0][j]
    xorl    %r13d, %r13d                # k = 0
.Lkv_loop:
    cmpq    %rdx, %r13                  # k < nk ?
    jge     .Lkv_done
    vbroadcastsd (%r11,%r13,8), %ymm5   # A[i][k] x4
    vmovupd (%r10), %ymm6               # B[k][j..j+3]
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4         # acc += A[i][k] * B[k][j..j+3]
    addq    %r14, %r10                  # r10 = &B[k+1][j]
    incq    %r13
    jmp     .Lkv_loop
.Lkv_done:
    vmulpd  %ymm8, %ymm4, %ymm4         # acc *= alpha
    vmovupd (%r12,%rbx,8), %ymm7        # C[i][j..j+3]
    vmulpd  %ymm9, %ymm7, %ymm7         # C *= beta
    vaddpd  %ymm7, %ymm4, %ymm4         # acc += beta*C
    vmovupd %ymm4, (%r12,%rbx,8)        # store C[i][j..j+3]
    addq    $4, %rbx                    # j += 4
    jmp     .Ljv_loop
.Ljv_done:

# ------- scalar column loop: remaining nj % 4 columns -------
.Ljs_loop:
    cmpq    %rsi, %rbx                  # j < nj ?
    jge     .Ljs_done
    vxorpd  %xmm4, %xmm4, %xmm4         # accumulator = 0
    leaq    (%r9,%rbx,8), %r10          # r10 = &B[0][j]
    xorl    %r13d, %r13d                # k = 0
.Lks_loop:
    cmpq    %rdx, %r13                  # k < nk ?
    jge     .Lks_done
    vmovsd  (%r11,%r13,8), %xmm5        # A[i][k]
    vmovsd  (%r10), %xmm6               # B[k][j]
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4         # acc += A[i][k] * B[k][j]
    addq    %r14, %r10                  # r10 = &B[k+1][j]
    incq    %r13
    jmp     .Lks_loop
.Lks_done:
    vmulsd  %xmm0, %xmm4, %xmm4         # acc *= alpha
    vmovsd  (%r12,%rbx,8), %xmm6        # C[i][j]
    vmulsd  %xmm1, %xmm6, %xmm6         # C *= beta
    vaddsd  %xmm6, %xmm4, %xmm4         # acc += beta*C
    vmovsd  %xmm4, (%r12,%rbx,8)        # store C[i][j]
    incq    %rbx                        # j += 1
    jmp     .Ljs_loop
.Ljs_done:

    addq    %r15, %r11                  # next A row: &A[i+1][0]
    addq    %r14, %r12                  # next C row: &C[i+1][0]
    incq    %rax                        # i += 1
    jmp     .Li_loop
.Li_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits

# x86-64 Linux, AT&T syntax
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#          double *C, const double *A, const double *B)
#
# System V calling convention for 8+ args:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = pointer to alpha (on stack for 4th arg? No, first 6 in registers)
#
# Wait, System V AMD64: first 6 integer/pointer args in registers:
#   rdi, rsi, rdx, rcx, r8, r9
# Then remaining on stack.
#
# Args: ni, nj, nk, alpha, beta, C, A, B
# That's 8 args. First 6 in registers:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = alpha (as double in xmm? No, alpha is double, passed in %xmm0)
#   %r8  = beta  (passed in %xmm1? No...)
#
# Actually for floating point, the first 8 floating point args go in XMM registers.
# But ni, nj, nk are integers (long), alpha and beta are doubles.
# So:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdi... wait, let me re-read.
#
# The prototype is: void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# 8 parameters.
#
# Integer/pointer params in order: ni, nj, nk, C, A, B -> 6 integer/pointer params
# Float params: alpha, beta -> 2 float params
#
# By System V AMD64:
# Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9 (first 6)
# Float args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7 (first 8)
#
# So:
#   %rdi  = ni
#   %rsi  = nj
#   %rdx  = nk
#   %rcx  = C
#   %r8   = A
#   %r9   = B
#   %xmm0 = alpha
#   %xmm1 = beta

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r12     # r12 = ni
    movq    %rsi, %r13     # r13 = nj
    movq    %rdx, %r14     # r14 = nk
    movq    %rcx, %r15     # r15 = C
    movq    %r8,  %rbx     # rbx = A
    # B is in %r9, keep in r9

    # alpha in xmm0, beta in xmm1

    # i loop
    xorl    %edi, %edi         # i = 0 (edi is part of rdi, we reused it)

.Li_check:
    cmpq    %rdi, %r12
    jge     .Ldone

    # Compute &C[i][0] = C + i * nj
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rax  # rax = &C[i][0]

    # Compute &A[i][0] = A + i * nk
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%rbx, %rcx, 8), %rcx  # rcx = &A[i][0]

    # Phase 1: C[i][j] *= beta for j = 0..nj-1
    # Use r8 as temp pointer for C row
    movq    %rax, %r8          # r8 = C[i] pointer
    movq    %r13, %rcx         # rcx = nj (count)

    # Vector part: process 4 doubles at a time using YMM
    # But beta is in xmm1, we need it in ymm1 for vector ops
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta broadcast

    movq    %rcx, %rdx
    shrq    $2, %rdx           # rdx = nj / 4

.Lbeta_vec_loop:
    testq   %rdx, %rdx
    je      .Lbeta_tail
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $32, %r8
    decq    %rdx
    jmp     .Lbeta_vec_loop

.Lbeta_tail:
    # Handle remaining nj % 4 elements
    movq    %r13, %rdx
    andq    $3, %rdx           # rdx = nj % 4

.Lbeta_tail_loop:
    testq   %rdx, %rdx
    je      .Lbeta_done
    vmulsd  %xmm1, (%r8)
    addq    $8, %r8
    decq    %rdx
    jmp     .Lbeta_tail_loop

.Lbeta_done:
    # Restore rax = C[i] pointer for phase 2
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rax  # rax = &C[i][0]

    # Phase 2: for k = 0 to nk-1
    xorl    %esi, %esi         # k = 0

.Lk_check:
    cmpq    %rsi, %r14
    jge     .Li_next

    # a = A[i][k]
    movq    %rsi, %rdx
    leaq    (%rcx, %rdx, 8), %rdx  # rdx = &A[i][k]
    movsd   (%rdx), %xmm2          # xmm2 = A[i][k]

    # temp = alpha * a
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2     # ymm2 = temp broadcast

    # B[k][0] = B + k * nj
    movq    %rsi, %rdx
    imulq   %r13, %rdx
    leaq    (%r9, %rdx, 8), %rdx  # rdx = &B[k][0]

    # Now: for j = 0..nj-1: C[i][j] += temp * B[k][j]
    # rax = &C[i][0], rdx = &B[k][0]
    movq    %rdx, %r8          # r8 = B[k] pointer

    # C[i] pointer is in rax
    movq    %r13, %rcx         # rcx = nj (count)

    # Vector part: 4 at a time
    movq    %rcx, %rdx         # rdx = nj/4
    shrq    $2, %rdx

.Linner_vec_loop:
    testq   %rdx, %rdx
    je      .Linner_tail
    # Load B[k][j..j+3]
    vmovupd (%r8), %ymm3
    # Load C[i][j..j+3]
    vmovupd (%rax), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3  # ymm3 = temp * B
    vaddpd  %ymm3, %ymm4, %ymm4  # ymm4 = C + temp*B
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    addq    $32, %r8
    decq    %rdx
    jmp     .Linner_vec_loop

.Linner_tail:
    # Handle remaining nj % 4 elements
    movq    %r13, %rdx
    andq    $3, %rdx           # rdx = nj % 4

.Linner_tail_loop:
    testq   %rdx, %rdx
    je      .Linner_done
    # C[i][j] += temp * B[k][j]
    movsd   (%r8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3  # xmm3 = temp * B[k][j]
    addsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %r8
    decq    %rdx
    jmp     .Linner_tail_loop

.Linner_done:
    # Next k
    incq    %rsi
    jmp     .Lk_check

.Li_next:
    incq    %rdi
    jmp     .Li_check

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm

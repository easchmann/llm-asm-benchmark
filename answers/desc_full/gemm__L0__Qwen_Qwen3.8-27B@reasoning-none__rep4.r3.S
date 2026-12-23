# x86-64 Linux, AT&T syntax
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#          double *C, const double *A, const double *B)
#
# System V AMD64 calling convention:
# Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9
# Float args: XMM0, XMM1, ...
#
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
    # B is in %r9

    # i loop
    xorl    %edi, %edi         # i = 0

.Li_check:
    cmpq    %rdi, %r12
    jge     .Ldone

    # Compute &C[i][0] = C + i * nj * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rax  # rax = &C[i][0]

    # Compute &A[i][0] = A + i * nk * 8
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%rbx, %rcx, 8), %rcx  # rcx = &A[i][0]

    # Phase 1: C[i][j] *= beta for j = 0..nj-1
    movq    %rax, %r8          # r8 = C[i] pointer
    movq    %r13, %rdx         # rdx = nj (count)

    # Vector part: process 4 doubles at a time using YMM
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta broadcast

    movq    %rdx, %rax
    shrq    $2, %rax           # rax = nj / 4

.Lbeta_vec_loop:
    testq   %rax, %rax
    je      .Lbeta_tail
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $32, %r8
    decq    %rax
    jmp     .Lbeta_vec_loop

.Lbeta_tail:
    # Handle remaining nj % 4 elements
    movq    %r13, %rdx
    andq    $3, %rdx           # rdx = nj % 4

.Lbeta_tail_loop:
    testq   %rdx, %rdx
    je      .Lbeta_done
    vmulsd  (%r8), %xmm1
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
    vmovsd  (%rdx), %xmm2          # xmm2 = A[i][k]

    # temp = alpha * a
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2     # ymm2 = temp broadcast

    # B[k][0] = B + k * nj * 8
    movq    %rsi, %rdx
    imulq   %r13, %rdx
    leaq    (%r9, %rdx, 8), %rdx  # rdx = &B[k][0]

    # Now: for j = 0..nj-1: C[i][j] += temp * B[k][j]
    # rax = &C[i][0], rdx = &B[k][0]
    movq    %rdx, %r8          # r8 = B[k] pointer

    # C[i] pointer is in rax
    movq    %r13, %rcx         # rcx = nj (count)

    # Vector part: 4 at a time
    movq    %rcx, %rdx         # rdx = nj
    shrq    $2, %rdx           # rdx = nj / 4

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
    vmovsd  (%r8), %xmm3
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

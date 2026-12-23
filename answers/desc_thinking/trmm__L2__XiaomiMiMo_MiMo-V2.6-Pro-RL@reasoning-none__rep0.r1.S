    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Compute B = alpha * A^T * B in-place.
#
# System V AMD64 ABI:
#   m     -> rdi
#   n     -> rsi
#   alpha -> xmm0
#   A     -> rdx
#   B     -> rcx
#
# A is m x m unit lower triangular (row-major): A[k][i] = 0 for k < i,
# 1 for k == i, and A[k][i] is used only for k > i.
# Hence A^T[i][k] = A[k][i] is unit upper triangular:
#   (A^T)[i][k] = 0     for k < i
#                 1     for k == i
#                 A[k][i] for k > i
#
# B := alpha * A^T * B means:
#   new B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# Process i from m-1 down to 0: at step i, all B[k][j] for k>i have already
# been updated to their final values.

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    vbroadcastsd %xmm0, %ymm15  # ymm15 = [alpha, alpha, alpha, alpha]

    # nvec = (n / 4) * 4
    movq    %r13, %rbp
    andq    $-4, %rbp

    # i goes from m-1 down to 0
    movq    %r12, %r9
    decq    %r9                 # r9 = i

.Li_loop:
    # vectorized columns j = 0, 4, 8, ... nvec-1
    xorq    %r8, %r8           # r8 = j

.Lblock_loop:
    cmpq    %rbp, %r8
    jge     .Lblock_done

    # ymm0 = alpha * B[i][j..j+3]
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovupd (%r15, %rax, 8), %ymm0
    vmulpd  %ymm0, %ymm15, %ymm0

    # accumulate: k = i+1 .. m-1
    leaq    1(%r9), %r10
.Lk_loop:
    cmpq    %r12, %r10
    jge     .Lk_done

    # load A[k][i], broadcast
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    vmovsd  (%r14, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # load B[k][j..j+3]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovupd (%r15, %rax, 8), %ymm2

    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm1 * ymm2

    incq    %r10
    jmp     .Lk_loop

.Lk_done:
    # store back to B[i][j..j+3]
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovupd %ymm0, (%r15, %rax, 8)

    addq    $4, %r8
    jmp     .Lblock_loop

.Lblock_done:
    # scalar tail: columns j = nvec .. n-1
    movq    %rbp, %r8           # r8 = j = nvec

.Ltail_col_loop:
    cmpq    %r13, %r8
    jge     .Ltail_done

    # compute B[i][j]
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15, %rax, 8), %rdi    # rdi = &B[i][j]

    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm0, %xmm15, %xmm0    # alpha * B[i][j]

    # k = i+1 .. m-1
    leaq    1(%r9), %r10
.Ltk_loop:
    cmpq    %r12, %r10
    jge     .Ltk_done

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    vmovsd  (%r14, %rax, 8), %xmm1

    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovsd  (%r15, %rax, 8), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %r10
    jmp     .Ltk_loop

.Ltk_done:
    vmovsd  %xmm0, (%rdi)

    incq    %r8
    jmp     .Ltail_col_loop

.Ltail_done:
    decq    %r9
    jns     .Li_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm

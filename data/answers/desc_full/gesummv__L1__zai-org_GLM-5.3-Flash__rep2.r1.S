# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 calling convention:
#   n     -> %rdi      A    -> %rsi     B   -> %rdx
#   tmp   -> %rcx      x    -> %r8      y   -> %r9
#   alpha -> %xmm0     beta -> %xmm1
#
# For each row i (0-based, n >= 1):
#   tmp[i] = sum_j A[i*n + j] * x[j]
#   yB     = sum_j B[i*n + j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * yB
#
# Straightforward scalar implementation (SSE2 only, no AVX state games,
# no horizontal reductions). Uses unrolled-free simple loops that are
# easy to verify. No external calls.

    .text
    .globl gesummv
    .p2align 4

gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r11              # r11 = n (element count per row/vector)
    mov  %rdi, %rbp
    shl  $3, %rbp                # rbp = n * 8 = row stride in bytes

    mov  %rsi, %r14              # r14 = base of current A row
    mov  %rdx, %r15              # r15 = base of current B row
    mov  %rcx, %rbx              # rbx = &tmp[i]
    mov  %r8,  %r12              # r12 = base of x (fixed)
    lea  (%r9,%rdi,8), %r13      # r13 = one-past-end of y
    movapd %xmm0, %xmm15         # xmm15 = alpha
    movapd %xmm1, %xmm14         # xmm14 = beta

.Lrow:
    pxor   %xmm0, %xmm0          # xmm0 = accA = 0  (sum of A[i][j]*x[j])
    pxor   %xmm1, %xmm1          # xmm1 = accB = 0  (sum of B[i][j]*x[j])
    xor    %eax, %eax            # rax = j = 0

.Lj:
    movsd  (%r14,%rax,8), %xmm2  # A[i*n + j]
    mulsd  (%r12,%rax,8), %xmm2  # A[i*n + j] * x[j]
    addsd  %xmm2, %xmm0          # accA += ...
    movsd  (%r15,%rax,8), %xmm2  # B[i*n + j]
    mulsd  (%r12,%rax,8), %xmm2  # B[i*n + j] * x[j]
    addsd  %xmm2, %xmm1          # accB += ...
    inc    %rax
    cmp    %r11, %rax
    jl     .Lj

    # tmp[i] = accA ; y[i] = alpha * tmp[i] + beta * accB
    movsd  %xmm0, (%rbx)         # tmp[i] = accA   (store before scaling xmm0)
    mulsd  %xmm15, %xmm0         # xmm0 = alpha * tmp[i]
    mulsd  %xmm14, %xmm1         # xmm1 = beta * accB
    addsd  %xmm0, %xmm1          # xmm1 = alpha*tmp[i] + beta*accB
    movsd  %xmm1, (%r9)          # y[i] = result

    add    $8, %r9               # advance &y[i]
    add    $8, %rbx              # advance &tmp[i]
    add    %rbp, %r14            # advance to next A row
    add    %rbp, %r15            # advance to next B row
    cmp    %r13, %r9
    jb     .Lrow

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gesummv, .-gesummv

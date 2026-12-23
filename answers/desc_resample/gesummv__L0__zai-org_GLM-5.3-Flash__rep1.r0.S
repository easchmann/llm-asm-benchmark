# gesummv.S
#
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 register mapping:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Computes:
#   for i:  tmp[i] = sum_j A[i][j]*x[j]
#           y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
# (scanned in exact sequential j order so results match the scalar reference)
#
    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    push   %rbx
    push   %r12
    push   %r13

    mov    %rdi, %r12          # r12 = n (loop bound, kept across loops)
    mov    %rsi, %r10          # r10 = rowA walker (starts at A)
    mov    %rdx, %rbx          # rbx = rowB walker (starts at B)
    vmovaps %xmm0, %xmm8       # xmm8 = alpha
    vmovaps %xmm1, %xmm9       # xmm9 = beta
    xor    %r13, %r13          # r13 = i = 0

.Louter:
    vxorpd %xmm2, %xmm2, %xmm2 # xmm2 = tmpAcc = 0.0
    vxorpd %xmm3, %xmm3, %xmm3 # xmm3 = yAcc   = 0.0
    mov    %r8, %rax           # rax = x walker (reset to x base)
    xor    %r11, %r11          # r11 = j = 0

.Linner:
    vmovsd (%rax), %xmm5       # xmm5 = x[j]
    vmulsd (%r10), %xmm5, %xmm6   # xmm6 = A[i][j] * x[j]
    vaddsd %xmm6, %xmm2, %xmm2    # tmpAcc += xmm6
    vmulsd (%rbx), %xmm5, %xmm7   # xmm7 = B[i][j] * x[j]
    vaddsd %xmm7, %xmm3, %xmm3    # yAcc += xmm7
    add    $8, %rax
    add    $8, %r10
    add    $8, %rbx
    inc    %r11
    cmp    %r12, %r11
    jl     .Linner

    # Advance row walkers to next row: += n * sizeof(double)
    lea    0(,%r12,8), %rax
    add    %rax, %r10
    add    %rax, %rbx

    # y[i] = alpha * tmpAcc + beta * yAcc ; tmp[i] = tmpAcc
    vmulsd %xmm2, %xmm8, %xmm2    # xmm2 = alpha * tmpAcc
    vmulsd %xmm3, %xmm9, %xmm3    # xmm3 = beta * yAcc
    vmovsd %xmm2, (%rcx)          # tmp[i] = tmpAcc
    vaddsd %xmm3, %xmm2, %xmm4    # xmm4 = alpha*tmpAcc + beta*yAcc
    vmovsd %xmm4, (%r9)           # y[i]

    add    $8, %rcx              # advance tmp walker
    add    $8, %r9               # advance y walker
    inc    %r13
    cmp    %r12, %r13
    jl     .Louter

    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gesummv, .-gesummv

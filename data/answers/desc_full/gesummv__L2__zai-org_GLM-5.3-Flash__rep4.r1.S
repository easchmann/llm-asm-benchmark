# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# Computes:  y = alpha * (A*x) + beta * (B*x)
#   Phase 1: tmp[i] = dot(A_row_i, x)
#   Phase 2: y[i]   = beta * dot(B_row_i, x) + alpha * tmp[i]
#
# The tmp pointer (rcx) is saved on the stack because it is advanced
# during Phase 1 and must be restored to the start of tmp for Phase 2.

    .text
    .globl gesummv
gesummv:
    push   %rbx
    push   %rcx                        # save original tmp pointer

    vbroadcastsd %xmm0, %ymm4          # ymm4 = alpha
    vbroadcastsd %xmm1, %ymm5          # ymm5 = beta

    movq   %rdi, %r10
    salq   $3, %r10                    # r10 = 8*n : row stride in bytes

    # ------------------------------------------------------------------
    # Phase 1: tmp[i] = dot(A_row_i, x)
    # ------------------------------------------------------------------
    movq   %rdi, %rbx
    andq   $-4, %rbx                   # rbx = n rounded down to multiple of 4
    xorl   %r11d, %r11d                # i = 0
.LrowA:
    vxorpd %ymm0, %ymm0, %ymm0         # vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3         # scalar tail accumulator
    xorl   %eax, %eax                  # j = 0

.LvecA:
    cmpq   %rbx, %rax
    jae    .LtailA
    vmovupd (%rsi,%rax,8), %ymm1       # A[i][j..j+3]
    vmovupd (%r8,%rax,8),  %ymm2       # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += A_row * x
    addq   $4, %rax
    jmp    .LvecA

.LtailA:
    cmpq   %rdi, %rax
    jae    .LhsumA
    vmovsd (%rsi,%rax,8), %xmm1        # A[i][j]
    vmovsd (%r8,%rax,8),  %xmm2        # x[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq   %rax
    jmp    .LtailA

.LhsumA:
    # horizontal sum of the 4 vector partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1      # both lanes = a1+a3
    vaddsd  %xmm1, %xmm0, %xmm0        # full dot product
    vaddsd  %xmm3, %xmm0, %xmm0        # add scalar tail
    vmovsd  %xmm0, (%rcx)              # tmp[i] = result

    addq   $8, %rcx                    # next tmp element
    addq   %r10, %rsi                  # next A row
    incq   %r11
    cmpq   %rdi, %r11
    jne    .LrowA

    pop    %rcx                        # restore tmp pointer to tmp[0]

    # ------------------------------------------------------------------
    # Phase 2: y[i] = beta * dot(B_row_i, x) + alpha * tmp[i]
    # ------------------------------------------------------------------
    movq   %rdi, %rbx
    andq   $-4, %rbx
    xorl   %r11d, %r11d                # i = 0
.LrowB:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm3, %xmm3, %xmm3
    xorl   %eax, %eax                  # j = 0

.LvecB:
    cmpq   %rbx, %rax
    jae    .LtailB
    vmovupd (%rdx,%rax,8), %ymm1       # B[i][j..j+3]
    vmovupd (%r8,%rax,8),  %ymm2       # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq   $4, %rax
    jmp    .LvecB

.LtailB:
    cmpq   %rdi, %rax
    jae    .LhsumB
    vmovsd (%rdx,%rax,8), %xmm1        # B[i][j]
    vmovsd (%r8,%rax,8),  %xmm2        # x[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq   %rax
    jmp    .LtailB

.LhsumB:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0        # xmm0 = dot(B_row_i, x)

    vmulsd  %xmm5, %xmm0, %xmm0        # * beta
    vmovsd  (%rcx), %xmm2              # tmp[i]
    vmulsd  %xmm4, %xmm2, %xmm2        # * alpha
    vaddsd  %xmm2, %xmm0, %xmm0        # beta*dot + alpha*tmp[i]
    vmovsd  %xmm0, (%r9)               # y[i] = result

    addq   $8, %rcx                    # next tmp element
    addq   $8, %r9                     # next y element
    addq   %r10, %rdx                  # next B row
    incq   %r11
    cmpq   %rdi, %r11
    jne    .LrowB

    vzeroupper
    pop    %rbx
    ret

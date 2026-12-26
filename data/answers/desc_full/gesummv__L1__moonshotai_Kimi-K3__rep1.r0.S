    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V ABI:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp
#   r8   = x
#   r9   = y

gesummv:
    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %rbp
    andq    $-4, %rbp               # n4 = n & ~3  (elements handled by vector loop)

    vmovapd %xmm0, %xmm6            # xmm6 = alpha
    vmovapd %xmm1, %xmm7            # xmm7 = beta

    movq    %rsi, %rax              # rax = current row of A
    movq    %rdx, %r11              # r11 = current row of B
    xorl    %r10d, %r10d            # i = 0

.Lrow:
    cmpq    %rdi, %r10
    jae     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = sum of A[i][j]*x[j]
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = sum of B[i][j]*x[j]
    xorl    %ebx, %ebx              # j = 0

# ---- vector part: 4 columns per iteration ----
.Lvec:
    cmpq    %rbp, %rbx
    jae     .Lhsum
    vmovupd (%r8,%rbx,8), %ymm1     # x[j..j+3]
    vmovupd (%rax,%rbx,8), %ymm0    # A[i][j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r11,%rbx,8), %ymm4    # B[i][j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rbx
    jmp     .Lvec

# ---- horizontal reduction of the 4 lanes ----
.Lhsum:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2     # xmm2 = sumA

    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3     # xmm3 = sumB

# ---- scalar remainder: n % 4 columns ----
.Lscalar:
    cmpq    %rdi, %rbx
    jae     .Lcombine
    vmovsd  (%r8,%rbx,8), %xmm1     # x[j]
    vmulsd  (%rax,%rbx,8), %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vmulsd  (%r11,%rbx,8), %xmm1, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    incq    %rbx
    jmp     .Lscalar

# ---- tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB ----可是.Lcombine:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i]
    vmulsd  %xmm6, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm7, %xmm3, %xmm3     # beta  * sumB
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i]

    leaq    (%rax,%rdi,8), %rax     # advance to next row of A
    leaq    (%r11,%rdi,8), %r11     # advance to next row of B
    incq    %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits

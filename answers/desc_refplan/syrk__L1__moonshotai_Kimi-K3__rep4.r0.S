# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V arguments:
#   n     = %rdi
#   m     = %rsi
#   alpha = %xmm0
#   beta  = %xmm1
#   C     = %rdx   (saved to %r9, then %rdx is reused as row index i)
#   A     = %rcx
#
# Register use:
#   %rbx        = m & -4           (multiple-of-4 bound for the vector k loop)
#   %r9         = current C row pointer, advances by 8*n per row
#   %r8         = A row i pointer, advances by 8*m per row
#   %r10        = A row j pointer, reset to A for each i, advances by 8*m per j
#   %r11        = j (runs 0..i inclusive: lower triangle only)
#   %rax        = k
#   %ymm2/%xmm2 = dot-product accumulator
#   %ymm3/%xmm3 = scratch
#   %xmm0, %xmm1 stay alpha and beta for the whole function

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m & -4
    movq    %rdx, %r9               # r9 = C row pointer
    movq    %rcx, %r8               # r8 = A row i pointer
    xorl    %edx, %edx              # i = 0

.Lrow:
    movq    %rcx, %r10              # r10 = A row j pointer (restart at A)
    xorl    %r11d, %r11d            # j = 0

.Lj:
    # d = sum over k of A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator = 0
    xorl    %eax, %eax              # k = 0

.Lvec:                              # 4 lanes at a time, k < m & -4
    cmpq    %rbx, %rax
    jae     .Lreduce
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec

.Lreduce:                           # fold 4 lanes to one scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ltail:                             # remaining k < m
    cmpq    %rsi, %rax
    jae     .Lupdate
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .Ltail

.Lupdate:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # A row j pointer += m doubles
    addq    $1, %r11                # ++j
    cmpq    %rdx, %r11
    jle     .Lj                     # while j <= i (lower triangle)

    leaq    (%r9,%rdi,8), %r9       # C row pointer += n doubles
    leaq    (%r8,%rsi,8), %r8       # A row i pointer += m doubles
    addq    $1, %rdx                # ++i
    cmpq    %rdi, %rdx
    jl      .Lrow                   # while i < n

    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits

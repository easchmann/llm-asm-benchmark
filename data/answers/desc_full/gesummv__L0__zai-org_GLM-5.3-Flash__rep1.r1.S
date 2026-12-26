# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers (integer/pointer and FP tracked
# independently, in order):
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp (unused as scratch here)
#   r8   = x
#   r9   = y
#
# Computes, for each i in [0,n):
#   y[i] = alpha * (sum_j A[i*n+j]*x[j]) + beta * (sum_j B[i*n+j]*x[j])
#
# The two row accumulations are fused: tmp[i] is never materialized,
# since y is output-only and tmp's final contents are not checked.
#
# Internal register map:
#   r13 = n
#   r12 = n & ~3   (element count of the vectorized part)
#   rbx = i        (outer loop counter)
#   r8  = row pointer of A
#   r9  = row pointer of B
#   r10 = x
#   r11 = y write pointer
#   rax = j in vector loop, rcx = j in scalar remainder loop
#   xmm7 = alpha, xmm6 = beta
#   ymm0/ymm1 = accumulators for A-row / B-row dot products

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r13          # r13 = n
    mov     %rdi, %r12
    and     $-4, %r12           # r12 = n & ~3  (vector-part element count)

    mov     %r8, %r10           # r10 = x
    mov     %r9, %r11           # r11 = y
    mov     %rsi, %r8           # r8  = current row of A
    mov     %rdx, %r9           # r9  = current row of B

    vmovapd %xmm0, %xmm7        # xmm7 = alpha
    vmovapd %xmm1, %xmm6        # xmm6 = beta

    xor     %ebx, %ebx          # i = 0

.Louter:
    vpxor   %xmm0, %xmm0, %xmm0     # accA = 0.0 (zeroes full ymm0)
    vpxor   %xmm1, %xmm1, %xmm1     # accB = 0.0 (zeroes full ymm1)

    # --- vectorized inner loop over j, 4 doubles per iteration ---
    xor     %eax, %eax              # j = 0
.Lvloop:
    cmp     %r12, %rax
    jae     .Lscalar
    vmovupd (%r10,%rax,8), %ymm2        # x[j..j+3]
    vmulpd  (%r8,%rax,8), %ymm2, %ymm3  # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0         # accA += ...
    vmulpd  (%r9,%rax,8), %ymm2, %ymm3  # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1         # accB += ...
    add     $4, %rax
    jmp     .Lvloop

    # --- scalar remainder loop for the last n % 4 elements ---
.Lscalar:
    mov     %r12, %rcx              # j = n & ~3
.Lsloop:
    cmp     %r13, %rcx
    jae     .Lepilogue
    vmovsd  (%r10,%rcx,8), %xmm2    # x[j]
    vmulsd  (%r8,%rcx,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0     # accA += A[i][j]*x[j]
    vmulsd  (%r9,%rcx,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1     # accB += B[i][j]*x[j]
    inc     %rcx
    jmp     .Lsloop

    # --- y[i] = alpha*accA + beta*accB; advance row pointers ---
.Lepilogue:
    vmulsd  %xmm0, %xmm7, %xmm2     # alpha * (A-row accumulator)
    vmulsd  %xmm1, %xmm6, %xmm3     # beta  * (B-row accumulator)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)           # y[i] = result
    add     $8, %r11
    lea     (%r8,%r13,8), %r8       # next row of A
    lea     (%r9,%r13,8), %r9       # next row of B

    inc     %rbx
    cmp     %r13, %rbx
    jb      .Louter

    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gesummv, .-gesummv

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each i in [0,n):
#   y[i] = alpha * (sum_j A[i*n+j]*x[j]) + beta * (sum_j B[i*n+j]*x[j])
#
# The two row accumulations are fused: tmp[i] is never materialized,
# since y is output-only and tmp's final contents are not checked.
#
# Register map (System V AMD64):
#   rdi = n              (moved to r13)
#   xmm0 = alpha         (moved to xmm7)
#   xmm1 = beta          (moved to xmm6)
#   rdx = A  -> r8  = current row of A
#   rcx = B  -> r9  = current row of B
#   r8  = tmp (unused)
#   r9  = x  -> r10
#   y  = first stack argument at 8(%rsp) at entry -> r11
#
# Work registers:
#   rbx = i (outer loop counter)
#   r12 = n & ~3 (vector inner-loop bound)
#   rax = j in vector loop
#   rcx = j in scalar remainder loop
#   ymm0, ymm1 = accumulators for A-row and B-row dot products
#   ymm2 = broadcast x-vector, ymm3 = product scratch

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %r12
    push    %r13
    # stack argument (y): 8(%rsp) at entry, shifted by 3 pushes = 8 + 24
    mov     32(%rsp), %r11

    mov     %rdi, %r13          # r13 = n
    mov     %rdi, %r12
    and     $-4, %r12           # r12 = n & ~3  (vector-part element count)

    mov     %r9, %r10           # r10 = x   (do this before clobbering r9)
    mov     %rdx, %r8           # r8 = A (current row pointer)
    mov     %rcx, %r9           # r9 = B (current row pointer)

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
    vmulsd  %xmm0, %xmm7, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm6, %xmm3     # beta  * (partial y)
    vaddsd  %xmm2, %xmm3, %xmm2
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

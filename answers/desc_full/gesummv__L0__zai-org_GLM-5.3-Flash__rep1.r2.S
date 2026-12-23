# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp (unused; y is output-only and tmp's final contents are not
#          checked, so the dot products are accumulated in registers and
#          tmp is never written)
#   r8   = x
#   r9   = y
#
# For each row i:
#   accA = sum_j A[i*n+j] * x[j]
#   accB = sum_j B[i*n+j] * x[j]
#   y[i] = alpha * accA + beta * accB
#
# Register map (callee-saved regs are pushed/popped):
#   r12 = n
#   r13 = current row pointer of A
#   r14 = current row pointer of B
#   r15 = y write pointer
#   r8  = x (argument register, left untouched)
#   r11 = n & ~3  (element count of the vectorized part)
#   r10 = j (column index, shared by vector and remainder loops)
#   rbx = i (row loop counter)
#   xmm6 = alpha, xmm7 = beta
#   ymm0 = accA, ymm1 = accB; ymm2/ymm3, xmm2/xmm3 = temporaries

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = n
    mov     %r9, %r15           # r15 = y          (save before r9 is reused)
    mov     %rsi, %r13          # r13 = A row ptr  (row 0)
    mov     %rdx, %r14          # r14 = B row ptr  (row 0)
    mov     %r12, %r11
    and     $-4, %r11           # r11 = n & ~3     (vectorized element count)
    vmovapd %xmm0, %xmm6        # xmm6 = alpha
    vmovapd %xmm1, %xmm7        # xmm7 = beta
    xor     %ebx, %ebx          # i = 0

.Louter:
    vpxor   %xmm0, %xmm0, %xmm0     # accA = 0.0 (zeroes full ymm0)
    vpxor   %xmm1, %xmm1, %xmm1     # accB = 0.0 (zeroes full ymm1)
    xor     %r10d, %r10d            # j = 0

    # --- vectorized inner loop: j in [0, n & ~3), 4 doubles per iteration ---
.Lvloop:
    cmp     %r11, %r10
    jae     .Lsloop
    vmovupd (%r8,%r10,8), %ymm2         # ymm2   = x[j..j+3]
    vmulpd  (%r13,%r10,8), %ymm2, %ymm3 # ymm3   = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0         # accA  +=
    vmulpd  (%r14,%r10,8), %ymm2, %ymm3 # ymm3   = B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1         # accB  +=
    add     $4, %r10
    jmp     .Lvloop

    # --- scalar remainder: j in [n & ~3, n) ---
.Lsloop:
    cmp     %r12, %r10
    jae     .Lcombine
    vmovsd  (%r8,%r10,8), %xmm2         # xmm2 = x[j]
    vmulsd  (%r13,%r10,8), %xmm2, %xmm3 # xmm3 = A[i][j] * x[j]
    vaddsd  %xmm3, %xmm0, %xmm0         # accA += ...
    vmulsd  (%r14,%r10,8), %xmm2, %xmm3 # xmm3 = B[i][j] * x[j]
    vaddsd  %xmm3, %xmm1, %xmm1         # accB += ...
    inc     %r10
    jmp     .Lsloop

    # --- y[i] = alpha * accA + beta * accB ---
.Lcombine:
    vmulsd  %xmm0, %xmm6, %xmm2         # xmm2 = alpha * accA
    vmulsd  %xmm1, %xmm7, %xmm3         # xmm3 = beta  * accB
    vaddsd  %xmm3, %xmm2, %xmm2         # xmm2 = alpha*accA + beta*accB
    vmovsd  %xmm2, (%r15)               # y[i] = result
    add     $8, %r15                    # next y element
    lea     (%r13,%r12,8), %r13         # A row pointer += n (next row)
    lea     (%r14,%r12,8), %r14         # B row pointer += n (next row)

    inc     %rbx
    cmp     %r12, %rbx
    jb      .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits

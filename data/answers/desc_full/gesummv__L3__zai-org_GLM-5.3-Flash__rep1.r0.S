/* call-id: 255977 */
    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers:
#   %rdi = n        %xmm0 = alpha
#   %rsi = A        %xmm1 = beta
#   %rdx = B        %rcx  = tmp (unused; y computed directly)
#   %r8  = x        %r9   = y
#
# For each row i:
#   sumA = sum_j A[i*n+j] * x[j]
#   sumB = sum_j B[i*n+j] * x[j]
#   y[i] = alpha*sumA + beta*sumB
#
# The dot products are computed 4 doubles at a time with AVX,
# with a scalar tail for the remaining 0..3 elements.

gesummv:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %r12              # r12 = A
    mov  %rdx, %r13              # r13 = B
    mov  %r8,  %r14              # r14 = x
    mov  %r9,  %rbx              # rbx = y (output pointer)
    mov  %rdi, %r15
    shl  $3,   %r15              # r15 = n * 8 = row stride in bytes

    vmovddup %xmm0, %xmm4        # xmm4 = alpha broadcast
    vmovddup %xmm1, %xmm5        # xmm5 = beta broadcast

    mov  %r12, %rdi              # rdi = current A row pointer
    mov  %r13, %r10              # r10 = current B row pointer
    mov  %rdi, %rsi              # rsi = outer row counter (n)
    movapd? no-op placeholder removed

.Lrow_loop:
    vxorpd %xmm0, %xmm0, %xmm0   # ymm0 = accumulator for A-row dot product
    vxorpd %xmm1, %xmm1, %xmm1   # ymm1 = accumulator for B-row dot product

    mov  %r15, %rax
    shr  $3,   %rax              # rax = n (element count for this row)
    mov  %rax, %rcx
    shr  $2,   %rcx              # rcx = number of full 4-element blocks
    mov  %r14, %r11              # r11 = pointer into x (reset every row)

    test %rcx, %rcx
    jz   .Lscalar_tail

    .p2align 4
.Lvec_loop:
    vmovupd (%r11), %ymm2        # x[j..j+3]
    vmovupd (%rdi), %ymm3        # A[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd (%r10), %ymm3        # B[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add  $32,  %r11
    add  $32,  %rdi
    add  $32,  %r10
    dec  %rcx
    jnz  .Lvec_loop

.Lscalar_tail:
    and  $3,   %rax              # remaining elements (n & 3)
    jz   .Lreduce
    .p2align 4
.Lscalar_loop:
    vmovsd (%r11), %xmm2         # x[j]
    vmovsd (%rdi), %xmm3         # A[i][j]
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd (%r10), %xmm3         # B[i][j]
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    add  $8,   %r11
    add  $8,   %rdi
    add  $8,   %r10
    dec  %rax
    jnz  .Lscalar_loop

.Lreduce:
    # horizontal sum of 4-lane accumulator: lanes 0..3
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0   # [s0+s2, s1+s3]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm0, %xmm0, %xmm0  # low lane = sumA
    vhaddpd %xmm1, %xmm1, %xmm1  # low lane = sumB

    vmulsd %xmm4, %xmm0, %xmm0   # alpha * sumA
    vmulsd %xmm5, %xmm1, %xmm1   # beta * sumB
    vaddsd %xmm1, %xmm0, %xmm0   # y[i]
    vmovsd %xmm0, (%rbx)
    add  $8,   %rbx

    dec  %rsi
    jnz  .Lrow_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits

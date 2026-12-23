/* call-id: 565315 */
    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 incoming arguments:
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
# Register allocation (all callee-saved, saved/restored):
#   %r12 = A base pointer      %rbx = y pointer (advances 8 bytes/row)
#   %r13 = B base pointer      %r15 = outer row counter
#   %r14 = x base pointer      %rbp = row stride in bytes (n * 8)
# Working (caller-saved):
#   %rdi = A row cursor   %r10 = B row cursor   %r11 = x cursor
#   %rax = per-row element count / tail count   %rcx = vector block count

gesummv:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r15              # r15 = n (row counter)
    mov  %rdi, %rbp
    shl  $3,   %rbp              # rbp = n * 8 = row stride in bytes
    mov  %rsi, %r12              # r12 = A
    mov  %rdx, %r13              # r13 = B
    mov  %r8,  %r14              # r14 = x
    mov  %r9,  %rbx              # rbx = y

    vmovddup %xmm0, %xmm4        # xmm4 = alpha broadcast
    vmovddup %xmm1, %xmm5        # xmm5 = beta broadcast

    .p2align 4
.Lrow_loop:
    vxorpd %xmm0, %xmm0, %xmm0   # accumulator for A-row dot product
    vxorpd %xmm1, %xmm1, %xmm1   # accumulator for B-row dot product

    mov  %r12, %rdi              # rdi = current A row
    mov  %r13, %r10              # r10 = current B row
    mov  %r14, %r11              # r11 = x (reset every row)

    mov  %rbp, %rax
    shr  $3,   %rax              # rax = n (elements in this row)
    mov  %rax, %rcx
    shr  $2,   %rcx              # rcx = number of full 4-element blocks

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
    # horizontal sum of the 4-lane accumulators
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

    add  %rbp, %r12              # advance A to next row
    add  %rbp, %r13              # advance B to next row
    dec  %r15
    jnz  .Lrow_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    leave
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits

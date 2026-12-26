# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n -> rdi, A -> rsi, B -> rdx, tmp -> rcx, x -> r8, y -> r9
#   alpha -> xmm0, beta -> xmm1
#
# Per row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# Callee-saved:  rbx = row stride (8*n), r12 = A row, r13 = B row,
#                r14 = y element, r15 = tmp element, r10 = x base
# Volatile:      rdi = row counter, rsi = vector limit (n & ~3),
#                r9 = n (tail bound), rcx = column index j
# YMM:           ymm2/ymm3 accumulators, ymm4/ymm5/ymm6 chunks
# Stack scratch: 32 bytes at 0(%rsp) for spill-reduce

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp               # 32-byte scratch, keeps rsp 16-aligned

    # Save the pointer arguments in callee-saved registers
    mov     %rsi, %r12              # r12 = current row of A
    mov     %rdx, %r13              # r13 = current row of B
    mov     %rcx, %r15              # r15 = current element of tmp
    mov     %r8,  %r10              # r10 = x base (constant)
    mov     %r9,  %r14              # r14 = current element of y
    mov     %rdi, %r9               # r9  = n (scalar-tail bound)

    # Derived values
    mov     %rdi, %rbx              # rbx = 8*n bytes (row stride)
    shl     $3, %rbx
    mov     %rdi, %rsi              # rsi = n - (n mod 4), vector loop limit
    and     $-4, %rsi               # rdi = row counter (n down to 1)

    .p2align 4
.Lrow_loop:
    # Fresh zero accumulators and column index
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for tmp[i]
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator for sum_j B[i][j]*x[j]
    xor     %rcx, %rcx              # j = 0

    # Vectorized inner loop: j in steps of 4 while j < n - (n mod 4)
    .p2align 4
.Lvec_loop:
    cmp     %rsi, %rcx
    jae     .Ltail_loop
    vmovupd (%r12,%rcx,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm5    # B[i][j..j+3]
    vmovupd (%r10,%rcx,8), %ymm6    # x[j..j+3]
    vmulpd  %ymm6, %ymm4, %ymm4     # A*x
    vaddpd  %ymm4, %ymm2, %ymm2     # into tmp accumulator (4 lanes)
    vmulpd  %ymm6, %ymm5, %ymm5     # B*x
    vaddpd  %ymm5, %ymm3, %ymm3     # into y accumulator (4 lanes)
    add     $4, %rcx
    jmp     .Lvec_loop

    # Scalar tail: last n mod 4 elements, exact bounds, no over-read
    .p2align 4
.Ltail_loop:
    cmp     %r9, %rcx
    jae     .Lhsum
    vmovsd  (%r12,%rcx,8), %xmm7    # A[i][j]
    vmulsd  (%r10,%rcx,8), %xmm7, %xmm7   # A[i][j]*x[j]
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  (%r13,%rcx,8), %xmm8    # B[i][j]
    vmulsd  (%r10,%rcx,8), %xmm8, %xmm8   # B[i][j]*x[j]
    vaddsd  %xmm8, %xmm3, %xmm3
    inc     %rcx
    jmp     .Ltail_loop

    # Horizontal reduction done explicitly and simply:
    # spill the 4 accumulator lanes to the stack and scalar-add them,
    # so every partial sum is guaranteed to be included.
    .p2align 4
.Lhsum:
    vmovupd %ymm2, (%rsp)           # spill tmp-accumulator lanes
    vmovsd  (%rsp), %xmm2
    vaddsd  8(%rsp), %xmm2, %xmm2
    vaddsd  16(%rsp), %xmm2, %xmm2
    vaddsd  24(%rsp), %xmm2, %xmm2  # xmm2 = sum_j A[i][j]*x[j]
    vmovsd  %xmm2, (%r15)           # tmp[i]

    vmovupd %ymm3, (%rsp)           # spill y-accumulator lanes
    vmovsd  (%rsp), %xmm3
    vaddsd  8(%rsp), %xmm3, %xmm3
    vaddsd  16(%rsp), %xmm3, %xmm3
    vaddsd  24(%rsp), %xmm3, %xmm3  # xmm3 = sum_j B[i][j]*x[j]

    # y[i] = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta * sum(B*x)
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14)           # y[i]

    # Advance to next row
    add     %rbx, %r12
    add     %rbx, %r13
    add     $8, %r14
    add     $8, %r15
    dec     %rdi
    jnz     .Lrow_loop

    vzeroupper
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gesummv, .-gesummv

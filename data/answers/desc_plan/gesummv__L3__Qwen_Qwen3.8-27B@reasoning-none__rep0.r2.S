# x86-64 Linux, System V calling convention
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# At entry:
#   rdi   = n
#   xmm0  = alpha
#   xmm1  = beta
#   rdx   = A
#   rcx   = B
#   r8    = tmp
#   r9    = x
#   [rsp+8] = y

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # r12 = n
    mov    %rdx, %r13      # r13 = A
    mov    %rcx, %r14      # r14 = B
    mov    %r8,  %r15      # r15 = tmp
    mov    %r9,  %rbx      # rbx = x
    mov    56(%rsp), %r11  # r11 = y

    sub    $16, %rsp       # room for alpha, beta
    movsd  %xmm0, -8(%rsp)   # save alpha
    movsd  %xmm1, -16(%rsp)  # save beta

    # Phase 1: tmp[i] = dot(A[i], x)
    xor    %eax, %eax      # i = 0
    test   %r12, %r12
    je     .Lphase2

.Louter1:
    # row_base = A + i * n * 8
    mov    %r12, %rcx
    imul   %rax, %rcx
    shl    $3, %rcx
    lea    (%r13, %rcx), %rcx   # rcx = row pointer of A

    # dot product: rcx=row, rbx=x, n in r10
    mov    %r12, %r10
    call   .Ldotprod

    # store to tmp[i]
    mov    %r12, %rcx
    imul   %rax, %rcx
    shl    $3, %rcx
    movsd  %xmm0, (%r15, %rcx)

    inc    %rax
    cmp    %r12, %rax
    jne    .Louter1

.Lphase2:
    xor    %eax, %eax      # i = 0

.Louter2:
    # row_base = B + i * n * 8
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    lea    (%r14, %rdx), %rdx   # rdx = row pointer of B

    # dot product
    mov    %rdx, %rcx
    mov    %r12, %r10
    call   .Ldotprod

    # xmm0 = dot_B
    # load tmp[i]
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    movsd  (%r15, %rdx), %xmm1   # xmm1 = tmp[i]

    # y[i] = beta * dot_B + alpha * tmp[i]
    movsd  -16(%rsp), %xmm2   # xmm2 = beta
    movsd  -8(%rsp),  %xmm3   # xmm3 = alpha

    mulsd  %xmm2, %xmm0       # dot_B * beta
    mulsd  %xmm3, %xmm1       # tmp[i] * alpha
    addsd  %xmm1, %xmm0       # sum

    # store to y[i]
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    movsd  %xmm0, (%r11, %rdx)

    inc    %rax
    cmp    %r12, %rax
    jne    .Louter2

.Lend:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

# .Ldotprod
# Inputs: rcx = row pointer, rbx = x pointer, r10 = n
# Output: xmm0 = dot product
# Clobbers: xmm0-xmm3, rcx, rbx, r10 (restored via stack), rdx
# Does NOT clobber: rax, r12, r13, r14, r15, r11
.Ldotprod:
    push   %rbx
    push   %rcx

    xorpd  %xmm0, %xmm0    # accumulator = 0

    # Vector loop: 4 doubles at a time (16 bytes each)
    cmp    $4, %r10
    jl     .Ldot_scalar_start

.Ldot_vec_loop:
    movupd (%rcx), %xmm1
    movupd (%rbx), %xmm2
    mulpd  %xmm2, %xmm1
    addpd  %xmm1, %xmm0
    add    $16, %rcx
    add    $16, %rbx
    sub    $4, %r10
    cmp    $4, %r10
    jge    .Ldot_vec_loop

.Ldot_scalar_start:
    test   %r10, %r10
    je     .Ldot_horizontal

.Ldot_scalar:
    movsd  (%rcx), %xmm1
    movsd  (%rbx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rcx
    add    $8, %rbx
    dec    %r10
    jne    .Ldot_scalar

.Ldot_horizontal:
    # Horizontal sum of xmm0: [a, b] -> a + b
    movhlps %xmm0, %xmm1     # xmm1 low 32 = high 32 of xmm0 = b
    addpd   %xmm0, %xmm1     # xmm1 low 64 = a + b
    movsd   %xmm1, %xmm0     # xmm0 = a + b

    pop    %rcx
    pop    %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits

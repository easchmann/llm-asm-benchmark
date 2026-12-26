.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp, r10 = x, r11 = y
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    mov    %rsp, %rbp

    mov    %rdi, %r13      # r13 = n
    mov    %rcx, %r14      # r14 = A
    mov    %r8,  %r15      # r15 = B
    mov    %r9,  %rbx      # rbx = tmp
    mov    %r10, %r12      # r12 = x
    # r11 = y (caller-saved, safe to use)

    movsd  %rsi, %xmm6     # xmm6 = alpha
    movsd  %rdx, %xmm7     # xmm7 = beta

    xor    %r10, %r10      # i = 0

.Louter:
    # row_offset = i * n * 8
    mov    %r13, %rax
    imul   %r10, %rax
    shl    $3, %rax

    lea    (%r14, %rax), %rcx    # rcx = &A[i*n]
    lea    (%r15, %rax), %rdx    # rdx = &B[i*n]
    mov    %r12, %rdi            # rdi = x

    vxorpd %xmm0, %xmm0, %xmm0   # acc_A = 0
    vxorpd %xmm1, %xmm1, %xmm1   # acc_B = 0

    mov    %r13, %r8
    shr    $1, %r8                # r8 = n / 2

.Lvec:
    test   %r8, %r8
    je     .Lvec_done
    vmovupd (%rcx), %xmm2
    vmovupd (%rdx), %xmm3
    vmovupd (%rdi), %xmm4
    vmulpd  %xmm2, %xmm4, %xmm2   # xmm2 = A * x
    vaddpd  %xmm2, %xmm0, %xmm0   # acc_A += A*x
    vmulpd  %xmm3, %xmm4, %xmm3   # xmm3 = B * x
    vaddpd  %xmm3, %xmm1, %xmm1   # acc_B += B*x
    add    $16, %rcx
    add    $16, %rdx
    add    $16, %rdi
    dec    %r8
    jmp    .Lvec

.Lvec_done:
    # Horizontal sum: reduce 2 doubles to scalar in low element
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm1, %xmm1, %xmm1

    # Scalar tail for odd n
    mov    %r13, %r8
    and    $1, %r8

.Lscalar:
    test   %r8, %r8
    je     .Lcompute
    vmovsd (%rcx), %xmm2
    vmulsd (%rdi), %xmm2, %xmm2   # xmm2 = A[i*n+tail] * x[tail]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%rdx), %xmm3
    vmulsd (%rdi), %xmm3, %xmm3   # xmm3 = B[i*n+tail] * x[tail]
    vaddsd %xmm3, %xmm1, %xmm1
    add    $8, %rcx
    add    $8, %rdx
    add    $8, %rdi
    dec    %r8
    jmp    .Lscalar

.Lcompute:
    # xmm0 low = dot(A[i,:], x) = tmp[i]
    # xmm1 low = dot(B[i,:], x)

    mov    %r10, %rax
    shl    $3, %rax

    # Store tmp[i]
    movsd  %xmm0, (%rbx, %rax)

    # y[i] = alpha * tmp[i] + beta * dot(B[i,:], x)
    vmulsd %xmm6, %xmm0, %xmm2    # xmm2 = alpha * tmp[i]
    vmulsd %xmm7, %xmm1, %xmm3    # xmm3 = beta * dot(B[i,:], x)
    vaddsd %xmm3, %xmm2, %xmm2    # xmm2 = alpha*tmp[i] + beta*dot(B[i,:],x)

    # Store y[i]
    movsd  %xmm2, (%r11, %rax)

    inc    %r10
    cmp    %r13, %r10
    jl     .Louter

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits

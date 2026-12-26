.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (const double*)
    # rdx = B (const double*)
    # rcx = tmp (double*)
    # r8  = x (const double*)
    # r9  = y (double*)

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    mov    %rsp, %rbp

    mov    %rdi, %r13      # r13 = n
    mov    %rsi, %r14      # r14 = A
    mov    %rdx, %r15      # r15 = B
    mov    %rcx, %rbx      # rbx = tmp
    mov    %r8,  %r12      # r12 = x
    # r9 = y (caller-saved, safe to use)
    vmovsd %xmm0, %xmm5    # xmm5 = alpha
    vmovsd %xmm1, %xmm6    # xmm6 = beta

    xor    %r11, %r11      # r11 = i = 0

.Louter:
    # Compute row offset = i * n * 8
    mov    %r13, %rax
    imul   %r11, %rax
    shl    $3, %rax

    lea    (%r14, %rax), %rcx    # rcx = &A[i*n]
    lea    (%r15, %rax), %rdx    # rdx = &B[i*n]
    mov    %r12, %rdi            # rdi = x

    vxorpd %xmm0, %xmm0, %xmm0   # acc_A = 0.0
    vxorpd %xmm1, %xmm1, %xmm1   # acc_B = 0.0

    # Vectorized main loop (2 doubles at a time)
    mov    %r13, %r8
    shr    $1, %r8                # r8 = n / 2 iterations

.Lvec:
    test   %r8, %r8
    je     .Lvec_done
    vmovupd (%rcx), %xmm2
    vmovupd (%rdx), %xmm3
    vmovupd (%rdi), %xmm4
    vmulpd  %xmm2, %xmm4, %xmm2   # A[j] * x[j]
    vaddpd  %xmm2, %xmm0, %xmm0   # acc_A += A*x
    vmulpd  %xmm3, %xmm4, %xmm3   # B[j] * x[j]
    vaddpd  %xmm3, %xmm1, %xmm1   # acc_B += B*x
    add    $16, %rcx
    add    $16, %rdx
    add    $16, %rdi
    dec    %r8
    jmp    .Lvec

.Lvec_done:
    # Horizontal reduction: sum the two doubles in each accumulator (SSE1)
    movhlps %xmm0, %xmm2          # xmm2 low = xmm0 high
    addsd   %xmm2, %xmm0          # xmm0 low = dot(A[i,:], x)
    movhlps %xmm1, %xmm3          # xmm3 low = xmm1 high
    addsd   %xmm3, %xmm1          # xmm1 low = dot(B[i,:], x)

    # Scalar tail for odd n
    mov    %r13, %r8
    and    $1, %r8

.Lscalar:
    test   %r8, %r8
    je     .Lcompute
    vmovsd (%rcx), %xmm2
    vmulsd (%rdi), %xmm2, %xmm2   # A[tail] * x[tail]
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%rdx), %xmm3
    vmulsd (%rdi), %xmm3, %xmm3   # B[tail] * x[tail]
    vaddsd %xmm3, %xmm1, %xmm1
    add    $8, %rcx
    add    $8, %rdx
    add    $8, %rdi
    dec    %r8
    jmp    .Lscalar

.Lcompute:
    # xmm0 low = dot(A[i,:], x) = tmp[i]
    # xmm1 low = dot(B[i,:], x)

    mov    %r11, %rax
    shl    $3, %rax               # rax = i * 8 (byte offset)

    # Store tmp[i]
    movsd  %xmm0, (%rbx, %rax)

    # y[i] = alpha * tmp[i] + beta * dot(B[i,:], x)
    vmulsd %xmm5, %xmm0, %xmm2    # xmm2 = alpha * tmp[i]
    vmulsd %xmm6, %xmm1, %xmm3    # xmm3 = beta * dot(B[i,:], x)
    vaddsd %xmm3, %xmm2, %xmm2    # xmm2 = final y[i]

    # Store y[i]
    movsd  %xmm2, (%r9, %rax)

    inc    %r11
    cmp    %r13, %r11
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

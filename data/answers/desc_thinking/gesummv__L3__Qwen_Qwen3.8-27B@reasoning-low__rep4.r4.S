.text
.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

gesummv:
    # System V x86-64 calling convention:
    # rdi  = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi  = A (const double *)
    # rdx  = B (const double *)
    # rcx  = tmp (double *)
    # r8   = x (const double *)
    # r9   = y (double *)

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = B
    movq    %rcx, %rbx      # rbx = tmp
    movq    %r8,  %r15      # r15 = x
    movq    %r9,  %rbp      # rbp = y
    # xmm0 = alpha, xmm1 = beta (preserved)

    xorq    %rax, %rax      # i = 0

.Louter:
    cmpq    %r12, %rax
    je      .Ldone

    # ===== tmp[i] = alpha * dot(A[i], x) =====
    movq    %rax, %rcx
    imulq   %r12, %rcx              # rcx = i * n
    leaq    (%r13, %rcx, 8), %rcx  # rcx = &A[i*n] = &A[i][0]

    xorq    %rsi, %rsi             # j = 0
    vxorpd  %xmm3, %xmm3, %xmm3   # accumulator = 0

.Ldot1:
    cmpq    %r12, %rsi
    jge     .Ldot1h

    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%r15, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    jmp     .Ldot1

.Ldot1h:
    vmulsd  %xmm0, %xmm3, %xmm3       # xmm3 = alpha * dot(A[i], x)
    vmovsd  %xmm3, (%rbx, %rax, 8)    # tmp[i] = alpha * dot

    # ===== y[i] = tmp[i] + beta * dot(B[i], x) =====
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r14, %rcx, 8), %rcx    # rcx = &B[i*n] = &B[i][0]

    xorq    %rsi, %rsi
    vxorpd  %xmm3, %xmm3, %xmm3

.Ldot2:
    cmpq    %r12, %rsi
    jge     .Ldot2h

    vmovsd  (%rcx, %rsi, 8), %xmm4
    vmulsd  (%r15, %rsi, 8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rsi
    jmp     .Ldot2

.Ldot2h:
    vmulsd  %xmm1, %xmm3, %xmm3       # xmm3 = beta * dot(B[i], x)
    vmovsd  (%rbx, %rax, 8), %xmm4   # xmm4 = tmp[i]
    vaddsd  %xmm3, %xmm4, %xmm3      # xmm3 = tmp[i] + beta * dot
    vmovsd  %xmm3, (%rbp, %rax, 8)   # y[i] = result

    incq    %rax
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .note.GNU-stack,"",@progbits

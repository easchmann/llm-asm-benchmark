.section .text
.global gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # System V AMD64 calling convention:
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
    movq %rdi, %rbp        # n
    movq %rsi, %r10        # A
    movq %rdx, %r11        # B
    movq %rcx, %r12        # tmp
    movq %r8,  %r13        # x
    movq %r9,  %r14        # y

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1    # ymm1 = [beta,  beta,  beta,  beta]

    xorq %rax, %rax                # i = 0

.row_loop:
    cmpq %rbp, %rax
    jge .done

    # Row offset = i * n
    movq %rax, %rbx
    imulq %rbp, %rbx               # rbx = i * n

    # Base pointers for row i of A and B
    leaq (%r10, %rbx, 8), %r15     # &A[i][0]
    leaq (%r11, %rbx, 8), %rbx     # &B[i][0] (reuse rbx)

    # Accumulators for dot products
    vxorpd %ymm2, %ymm2, %ymm2     # acc_A = 0
    vxorpd %ymm3, %ymm3, %ymm3     # acc_B = 0

    xorq %rcx, %rcx                # j = 0

.inner_loop_vec:
    # Vectorized loop: process 4 doubles per iteration while j+3 < n
    leaq 3(%rcx), %rdx
    cmpq %rbp, %rdx
    jge .inner_loop_scalar

    vmovupd (%r15, %rcx, 8), %ymm4     # A[i][j:j+3]
    vmovupd (%rbx, %rcx, 8), %ymm5     # B[i][j:j+3]
    vmovupd (%r13, %rcx, 8), %ymm6     # x[j:j+3]

    vmulpd %ymm6, %ymm4, %ymm4         # A[i][j:j+3] * x[j:j+3]
    vmulpd %ymm6, %ymm5, %ymm5         # B[i][j:j+3] * x[j:j+3]

    vaddpd %ymm4, %ymm2, %ymm2         # acc_A += ...
    vaddpd %ymm5, %ymm3, %ymm3         # acc_B += ...

    addq $4, %rcx
    jmp .inner_loop_vec

.inner_loop_scalar:
    # Scalar cleanup for remaining 0-3 elements
    cmpq %rbp, %rcx
    jge .horizontal_add

    movsd (%r15, %rcx, 8), %xmm4       # A[i][j]
    movsd (%rbx, %rcx, 8), %xmm5       # B[i][j]
    movsd (%r13, %rcx, 8), %xmm6       # x[j]

    mulsd %xmm6, %xmm4                 # A[i][j] * x[j]
    mulsd %xmm6, %xmm5                 # B[i][j] * x[j]

    vaddsd %xmm4, %xmm2, %xmm2         # acc_A[0] += ...
    vaddsd %xmm5, %xmm3, %xmm3         # acc_B[0] += ...

    incq %rcx
    jmp .inner_loop_scalar

.horizontal_add:
    # Horizontal sum of acc_A (ymm2) -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2        # xmm2[0] = sum of 4 elements

    # Horizontal sum of acc_B (ymm3) -> xmm3[0]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3        # xmm3[0] = sum of 4 elements

    # tmp[i] = sum_A
    vmovsd %xmm2, (%r12, %rax, 8)

    # y[i] = alpha * tmp[i] + beta * sum_B
    # sum_B in xmm3, tmp[i] in xmm2
    vmulsd %xmm0, %xmm2, %xmm4         # alpha * tmp[i]
    vmulsd %xmm1, %xmm3, %xmm5         # beta * sum_B
    vaddsd %xmm5, %xmm4, %xmm4         # alpha*tmp + beta*sum_B

    vmovsd %xmm4, (%r14, %rax, 8)      # y[i]

    incq %rax
    jmp .row_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv

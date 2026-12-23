    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp       # align stack to 16 bytes after pushes (6 pushes = 48, +8 = 56, so 8 to 64)

    movq %rdi, %r14     # n
    movq %rcx, %r15     # tmp base
    movq %r9, %r13      # y base

    # Save alpha, beta in callee-saved registers (use xmm8-xmm15 which are callee-saved)
    vmovupd %xmm0, %xmm8
    vmovupd %xmm1, %xmm9

    xorq %r12, %r12     # i = 0

.Lrow_loop:
    cmpq %r14, %r12
    jge .Ldone

    # compute tmp[i] = A[i][0]*x[0] + ... + A[i][n-1]*x[n-1]
    leaq (%r12,%r14,8), %r10   # i*n*8 (i * n * 8)
    movq %rsi, %r11            # A base
    addq %r10, %r11            # row i of A
    movq %r8, %rbx             # x base

    vxorpd %ymm0, %ymm0, %ymm0  # sum0 = 0.0 (for tmp)
    xorq %r9, %r9               # j = 0

.Ltmp_inner:
    # process 4 elements (AVX2)
    cmpq %r14, %r9
    jge .Ltmp_done

    # If at least 4 elements remain
    movq %r14, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl .Ltmp_scalar

    vmovupd (%r11,%r9,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm2    # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3     # multiply
    vaddpd %ymm3, %ymm0, %ymm0     # accumulate

    addq $4, %r9
    jmp .Ltmp_inner

.Ltmp_scalar:
    vmovsd (%r11,%r9,8), %xmm1
    vmovsd (%rbx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .Ltmp_inner

.Ltmp_done:
    vzeroupper
    # Reduce the vector sum to scalar
    # Extract 64-bit lanes, add pairwise
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # now low 64-bit of xmm0 has tmp[i]
    vmovsd %xmm0, (%r15,%r12,8)   # tmp[i] = ...

    # compute y[i] = B[i][0]*x[0] + ... + B[i][n-1]*x[n-1]
    movq %rdx, %r11              # B base
    addq %r10, %r11              # row i of B

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0
    xorq %r9, %r9
.Lb_inner:
    cmpq %r14, %r9
    jge .Lb_done

    movq %r14, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl .Lb_scalar

    vmovupd (%r11,%r9,8), %ymm1   # B[i][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm2   # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %r9
    jmp .Lb_inner

.Lb_scalar:
    vmovsd (%r11,%r9,8), %xmm1
    vmovsd (%rbx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .Lb_inner

.Lb_done:
    vzeroupper
    # reduce y sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0  # y[i] sum

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmovsd (%r15,%r12,8), %xmm1   # tmp[i]
    vmovsd %xmm8, %xmm2           # alpha (use xmm8 which we saved)
    vmulsd %xmm2, %xmm1, %xmm1    # alpha * tmp[i]
    vmovsd %xmm9, %xmm2           # beta (use xmm9)
    vmulsd %xmm2, %xmm0, %xmm0    # beta * sumB
    vaddsd %xmm0, %xmm1, %xmm0    # final
    vmovsd %xmm0, (%r13,%r12,8)   # y[i] = result

    incq %r12
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gesummv, .-gesummv

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save alpha and beta on stack
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)

    # Save tmp_base in r14 (callee-saved)
    movq %rcx, %r14

    # n in r10
    movq %rdi, %r10

    testq %r10, %r10
    jle .Lend

    # i = 0
    xorl %eax, %eax

.Louter:
    cmpq %r10, %rax
    jge .Lend

    # r11 = i * n
    movq %rax, %r11
    imulq %r10, %r11

    # r12 = A_row = A + i*n*8
    leaq (%rsi,%r11,8), %r12
    # r13 = B_row = B + i*n*8
    leaq (%rdx,%r11,8), %r13
    # r15 = tmp_i_ptr = tmp_base + i*8
    leaq (%r14,%rax,8), %r15
    # rbx = y_i_ptr = y_base + i*8
    leaq (%r9,%rax,8), %rbx

    # vec_len = n & ~3
    movq %r10, %r11
    andq $-4, %r11

    # Vector accumulators set to 0
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # j = 0
    xorl %ecx, %ecx

.Linner_vec:
    cmpq %r11, %rcx
    jge .Lafter_vec

    vmovupd (%r12,%rcx,8), %ymm4   # 4 A elements
    vmovupd (%r13,%rcx,8), %ymm5   # 4 B elements
    vmovupd (%r8,%rcx,8), %ymm6    # 4 x elements

    vmulpd %ymm6, %ymm4, %ymm4     # A * x
    vaddpd %ymm4, %ymm2, %ymm2     # tmp_acc += A*x

    vmulpd %ymm6, %ymm5, %ymm5     # B * x
    vaddpd %ymm5, %ymm3, %ymm3     # y_acc += B*x

    addq $4, %rcx
    jmp .Linner_vec

.Lafter_vec:
    # Reduce tmp_acc (ymm2) to scalar xmm6
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm6           # tmp_sum

    # Reduce y_acc (ymm3) to scalar xmm7
    vperm2f128 $1, %ymm3, %ymm3, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    vextractf128 $1, %ymm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm7           # y_sum

    # Scalar remainder: j from vec_len to n-1
    movq %r11, %rcx

.Linner_scalar:
    cmpq %r10, %rcx
    jge .Ldone_scalar

    vmovsd (%r12,%rcx,8), %xmm0
    vmulsd (%r8,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6

    vmovsd (%r13,%rcx,8), %xmm1
    vmulsd (%r8,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm7, %xmm7

    incq %rcx
    jmp .Linner_scalar

.Ldone_scalar:
    # y_final = alpha * tmp_sum + beta * y_sum
    movsd (%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0

    # store y[i]
    movsd %xmm0, (%rbx)
    # store tmp[i] (optional)
    movsd %xmm6, (%r15)

    incq %rax
    jmp .Louter

.Lend:
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv

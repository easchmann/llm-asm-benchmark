.text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12          # A
    movq %rdx, %r13          # B
    movq %rcx, %r14          # tmp
    movq %r8, %r15           # x
    movq %r9, %rbx           # y
    movq %rdi, %r10          # n
    movq %r10, %rdi          # row loop counter
    imulq $8, %r10, %r11    # stride = n * 8 bytes

    vmovapd %xmm0, %xmm8     # alpha
    vmovapd %xmm1, %xmm9     # beta

.row_loop:
    test %rdi, %rdi
    jz .done

    vxorpd %ymm0, %ymm0, %ymm0   # sumA = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB = 0
    movq %r15, %rsi              # rsi = x

    movq %r10, %rcx
    shrq $2, %rcx                # n / 4
    test %rcx, %rcx
    jz .tail_loop

.vec_loop:
    vmovupd (%rsi), %ymm2        # x[j..j+3]
    vmovupd (%r12), %ymm3        # A[i][j..j+3]
    vmovupd (%r13), %ymm4        # B[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    add $32, %rsi
    add $32, %r12
    add $32, %r13
    dec %rcx
    jnz .vec_loop

.tail_loop:
    movq %r10, %rcx
    andq $3, %rcx                # n % 4
    test %rcx, %rcx
    jz .reduce

.scalar_loop:
    vmovsd (%rsi), %xmm2
    vmovsd (%r12), %xmm3
    vmovsd (%r13), %xmm4
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    vmulsd %xmm2, %xmm4, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    add $8, %rsi
    add $8, %r12
    add $8, %r13
    dec %rcx
    jnz .scalar_loop

.reduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vmovsd %xmm0, (%r14)         # tmp[i] = sumA

    vmulsd %xmm8, %xmm0, %xmm0   # alpha * tmp[i]
    vmulsd %xmm9, %xmm1, %xmm1   # beta * sumB
    vaddsd %xmm1, %xmm0, %xmm0   # y[i] = alpha*tmp + beta*sumB

    vmovsd %xmm0, (%rbx)         # store y[i]

    add $8, %r14
    add $8, %rbx
    # r12 and r13 already point to the start of the next row

    dec %rdi
    jmp .row_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gesummv, .-gesummv

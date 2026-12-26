.text
.globl gesummv
.type gesummv,@function
gesummv:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    push %rbx
    push %r12
    push %r13

    movq %rdi, %r10          # r10 = n
    testq %r10, %r10
    jle .Ldone

    vmovapd %xmm0, %xmm14    # alpha kept across loop
    vmovapd %xmm1, %xmm15    # beta kept across loop

    xorq %r11, %r11          # i = 0

.Louter:
    movq %r11, %rax
    imulq %r10, %rax         # i*n
    leaq (%rsi,%rax,8), %r12 # A row pointer
    leaq (%rdx,%rax,8), %r13 # B row pointer

    xorq %rbx, %rbx          # j = 0
    vxorpd %ymm2, %ymm2, %ymm2  # vector sum_a
    vxorpd %ymm3, %ymm3, %ymm3  # vector sum_b
    vxorpd %xmm8, %xmm8, %xmm8  # scalar tail sum_a
    vxorpd %xmm9, %xmm9, %xmm9  # scalar tail sum_b

.Linner_vec:
    leaq 4(%rbx), %rax
    cmpq %r10, %rax
    jg .Linner_tail

    vmovupd (%r12,%rbx,8), %ymm4   # A row chunk
    vmovupd (%r13,%rbx,8), %ymm5   # B row chunk
    vmovupd (%r8,%rbx,8), %ymm6    # x chunk
    vmulpd %ymm4, %ymm6, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    addq $4, %rbx
    jmp .Linner_vec

.Linner_tail:
    cmpq %r10, %rbx
    jge .Lreduce

    vmovsd (%r12,%rbx,8), %xmm4
    vmovsd (%r13,%rbx,8), %xmm5
    vmovsd (%r8,%rbx,8), %xmm6
    vmulsd %xmm6, %xmm4, %xmm4
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm4, %xmm8, %xmm8
    vaddsd %xmm5, %xmm9, %xmm9
    incq %rbx
    jmp .Linner_tail

.Lreduce:
    # reduce ymm2 (sum_a vector) to scalar and add tail
    vextractf128 $1, %ymm2, %xmm10
    vaddpd %xmm10, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm8, %xmm2, %xmm2

    # reduce ymm3 (sum_b vector) to scalar and add tail
    vextractf128 $1, %ymm3, %xmm10
    vaddpd %xmm10, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm9, %xmm3, %xmm3

    vmovsd %xmm2, (%rcx,%r11,8)   # tmp[i] = sum_a

    vmulsd %xmm14, %xmm2, %xmm4   # alpha*sum_a
    vmulsd %xmm15, %xmm3, %xmm5   # beta*sum_b
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r11,8)    # y[i]

    incq %r11
    cmpq %r10, %r11
    jl .Louter

.Ldone:
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gesummv, .-gesummv

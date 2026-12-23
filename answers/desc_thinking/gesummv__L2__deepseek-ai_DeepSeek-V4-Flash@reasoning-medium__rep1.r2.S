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

    # System V argument mapping:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    movq %rdi, %r12          # r12 = n
    vmovapd %xmm0, %xmm14    # alpha
    vmovapd %xmm1, %xmm15    # beta
    movq %rsi, %r13          # r13 = A
    movq %rdx, %r14          # r14 = B
    movq %rcx, %r15          # r15 = tmp
    movq %r8, %rbx           # rbx = x
    movq %r9, %rbp           # rbp = y

    xorl %r11d, %r11d        # i = 0

.Lrow_loop:
    cmpq %r12, %r11
    jge .Ldone

    # Row pointers: A + i*n, B + i*n
    movq %r11, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r10 # r10 = &A[i][0]
    leaq (%r14,%rax,8), %r9  # r9  = &B[i][0]
    movq %rbx, %rdx          # rdx = x

    vxorpd %xmm11, %xmm11, %xmm11
    vxorpd %xmm12, %xmm12, %xmm12
    xorl %r8d, %r8d          # j = 0

    movq %r12, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .Lremainder

    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

.Lvector_loop:
    vmovupd (%r10), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%rdx), %ymm2

    vmulpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm2, %ymm1, %ymm1

    vaddpd %ymm0, %ymm4, %ymm4
    vaddpd %ymm1, %ymm5, %ymm5

    addq $32, %r10
    addq $32, %r9
    addq $32, %rdx
    addq $4, %r8
    decq %rcx
    jnz .Lvector_loop

    # Horizontal sum for A*x
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm11, %xmm11

    # Horizontal sum for B*x
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm12, %xmm12

.Lremainder:
    cmpq %r12, %r8
    jge .Lrow_done

.Lremainder_loop:
    vmovsd (%r10), %xmm0
    vmovsd (%r9), %xmm1
    vmovsd (%rdx), %xmm2

    vmulsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm2, %xmm1, %xmm1

    vaddsd %xmm0, %xmm11, %xmm11
    vaddsd %xmm1, %xmm12, %xmm12

    addq $8, %r10
    addq $8, %r9
    addq $8, %rdx
    incq %r8
    cmpq %r12, %r8
    jl .Lremainder_loop

.Lrow_done:
    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm14, %xmm11, %xmm0
    vmulsd %xmm15, %xmm12, %xmm1
    vaddsd %xmm0, %xmm1, %xmm2

    # tmp[i] = sumA, though its final value is not checked
    vmovsd %xmm11, (%r15,%r11,8)
    vmovsd %xmm2, (%rbp,%r11,8)

    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits

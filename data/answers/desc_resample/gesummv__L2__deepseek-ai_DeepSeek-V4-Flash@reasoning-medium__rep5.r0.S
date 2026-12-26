    .text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B
    movq %r8, %rbx           # tmp (unused)
    movq %r9, %r15           # x
    movq 16(%rbp), %rbx      # y

    vmovsd %xmm0, %xmm13     # alpha
    vmovsd %xmm1, %xmm14     # beta

    cmpq $0, %r12
    je .Ldone

    xorq %r10, %r10          # i = 0
.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    # row base pointers
    movq %r10, %rax
    imulq %r12, %rax         # i*n
    leaq (%r13,%rax,8), %r8  # A_row
    leaq (%r14,%rax,8), %r9  # B_row

    # accumulators = 0
    vxorpd %ymm6, %ymm6, %ymm6   # sumA
    vxorpd %ymm7, %ymm7, %ymm7   # sumB

    xorq %r11, %r11          # j = 0

    cmpq $4, %r12
    jl .Lscalar_loop

    # vector loop, 4 doubles at a time
    movq %r12, %rax
    subq $4, %rax            # max_j = n-4
.Lvector_loop:
    cmpq %rax, %r11
    jg .Lvector_done

    vmovupd (%r8,%r11,8), %ymm0
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%r15,%r11,8), %ymm2
    vmulpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm0, %ymm6, %ymm6
    vaddpd %ymm1, %ymm7, %ymm7

    addq $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # reduce ymm6 and ymm7 to scalar sums
    vextractf128 $1, %ymm6, %xmm0
    vaddpd %xmm0, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6

    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7

.Lscalar_loop:
    cmpq %r12, %r11
    jge .Lrow_done

    movsd (%r8,%r11,8), %xmm0
    movsd (%r9,%r11,8), %xmm1
    movsd (%r15,%r11,8), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm6
    addsd %xmm1, %xmm7

    incq %r11
    jmp .Lscalar_loop

.Lrow_done:
    # y[i] = alpha * sumA + beta * sumB
    vmovsd %xmm13, %xmm0
    vmovsd %xmm14, %xmm1
    vmulsd %xmm0, %xmm6, %xmm0
    vmulsd %xmm1, %xmm7, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r10, %rax
    shlq $3, %rax            # i * 8
    vmovsd %xmm0, (%rbx,%rax,1)

    incq %r10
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

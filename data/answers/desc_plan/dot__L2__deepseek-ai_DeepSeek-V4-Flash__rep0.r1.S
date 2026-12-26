.globl dot
dot:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x
    movq %rdx, %rbp          # y

    # Initialize accumulator to 0
    vxorpd %xmm0, %xmm0, %xmm0

    # divide n by 4
    movq %rbx, %rax
    xorl %edx, %edx
    movl $4, %ecx
    divq %rcx                # rax = vec_count, rdx = rem
    movq %rdx, %r14          # remainder

    # vector loop
    xorl %r13d, %r13d        # i = 0
    testq %rax, %rax
    jz .scalar_loop

    vxorpd %ymm1, %ymm1, %ymm1

    movq %rax, %r15          # loop count

.vector_loop:
    vmovupd (%r12,%r13,8), %ymm2
    vmovupd (%rbp,%r13,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $4, %r13
    decq %r15
    jnz .vector_loop

    # reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.scalar_loop:
    testq %r14, %r14
    jz .done

    xorl %ecx, %ecx          # j = 0
.scalar_iter:
    movsd (%r12,%r13,8), %xmm2
    movsd (%rbp,%r13,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    incq %r13
    incq %rcx
    cmpq %r14, %rcx
    jl .scalar_iter

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

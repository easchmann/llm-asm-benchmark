.globl trmv
trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # L pointer (current row)
    movq %rdx, %r13          # x base
    movq %rcx, %r14          # y pointer

    xorl %r15d, %r15d        # i = 0

    # stride = 8*n
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %rbp          # stride in rbp

outer_loop:
    cmpq %rbx, %r15
    jge done

    # zero y[i]
    movq $0, (%r14)

    # set up inner loop: length = i+1
    movq %r15, %rdx
    incq %rdx                # rdx = i+1

    # vector accumulator = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # number of full 4-vectors: (i+1) / 4
    movq %rdx, %rcx
    shrq $2, %rcx            # rcx = full groups

    # reset L pointer for this row: it's already at row start (r12)
    # reset x pointer to base for this row: r13 is base, but we'll use r9 as movable
    movq %r13, %r9           # r9 = x pointer (start at x[0])

    xorl %r8d, %r8d          # k = 0 (group index)

vector_loop:
    cmpq %rcx, %r8
    jge vector_done

    vmovupd (%r12), %ymm1    # L[i*n + 4k .. +3]
    vmovupd (%r9), %ymm2     # x[4k .. 4k+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %r12
    addq $32, %r9
    incq %r8
    jmp vector_loop

vector_done:
    # horizontal sum of ymm0 into xmm0 low
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0   # xmm0[0] = sum of all 4 elements

    # tail count = (i+1) & 3
    movq %rdx, %rax
    andq $3, %rax

tail_loop:
    testq %rax, %rax
    jz tail_done

    movsd (%r12), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq $8, %r12
    addq $8, %r9
    decq %rax
    jmp tail_loop

tail_done:
    movsd %xmm0, (%r14)      # store y[i]

    # advance pointers for next row
    addq $8, %r14            # y++
    addq %rbp, %r12          # L += stride
    incq %r15                # i++
    jmp outer_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

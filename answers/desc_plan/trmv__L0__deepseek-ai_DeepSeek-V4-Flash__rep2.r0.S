.globl trmv
trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # L (current row start pointer)
    movq %rdx, %r13          # x base
    movq %rcx, %r14          # y base
    xorl %r15d, %r15d        # i = 0

    # compute row stride = 8*n
    leaq (%rbx,%rbx,8), %rax # 8*n*8? actually 9*n*8 wrong; fix:
    # We need 8*n bytes; n is count of doubles, each 8 bytes.
    # So stride = n << 3
    shlq $3, %rax            # but we didn't set rax yet; redo properly

    # recompute correctly: stride = 8*n
    movq %rbx, %rax
    shlq $3, %rax            # 8*n

    pushq %rax               # save stride (callee-saved regs already pushed)
    movq %rax, %rbp          # keep stride in rbp (we will restore later)

outer_loop:
    cmpq %rbx, %r15
    jge done

    # y[i] = 0.0
    movq $0, (%r14)

    # vector accumulator = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # length of inner loop = i+1
    movq %r15, %rdx
    incq %rdx                # rdx = i+1

    # full groups = (i+1) >> 2
    movq %rdx, %rcx
    shrq $2, %rcx            # rcx = full groups

    # pointer to L row start already in r12
    # pointer to x base in r13 (we will restore after tail)
    movq %r13, %r9           # save x base

    xorl %r8d, %r8d          # k = 0
vector_loop:
    cmpq %rcx, %r8
    jge vector_done

    vmovupd (%r12), %ymm1    # load 4 L values
    vmovupd (%r9), %ymm2     # load 4 x values
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %r12           # advance L by 4 doubles
    addq $32, %r9            # advance x by 4 doubles
    incq %r8
    jmp vector_loop

vector_done:
    # horizontal add of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0   # xmm0[0] = sum of 4

    # tail = (i+1) & 3
    movq %rdx, %rax
    andq $3, %rax            # tail count in rax

    # tail loop: j from k*4 to i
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
    movsd %xmm0, (%r14)      # y[i] = sum

    # advance pointers for next row
    addq $8, %r14            # y++
    addq %rbp, %r12          # L += stride
    incq %r15                # i++
    jmp outer_loop

done:
    popq %rax                # remove saved stride (not needed)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.globl gemver
.type gemver, @function
gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r14          # n
    movq %rsi, %r15          # A
    movq %rdx, %rdi          # u1
    movq %rcx, %rbx          # v1
    movq %r8, %r12           # u2
    movq %r9, %r13           # v2

    # Save alpha, beta in non-volatile XMM registers
    movapd %xmm0, %xmm12     # alpha
    movapd %xmm1, %xmm13     # beta

    # Allocate 32 bytes for local pointers (w, x, y, z)
    subq $32, %rsp

    # Load stack arguments and store them in local slots
    movq 80(%rsp), %rax      # original stack offset of w
    movq %rax, 0(%rsp)
    movq 88(%rsp), %rax      # original stack offset of x
    movq %rax, 8(%rsp)
    movq 96(%rsp), %rax      # original stack offset of y
    movq %rax, 16(%rsp)
    movq 104(%rsp), %rax     # original stack offset of z
    movq %rax, 24(%rsp)

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r8, %r8            # i = 0
    movq %r15, %rsi          # rowptr = A
outer1:
    cmpq %r14, %r8
    jge end_outer1

    # load u1[i] and u2[i]
    movq %rdi, %rax          # u1
    movsd (%rax,%r8,8), %xmm0
    movq %r12, %rax          # u2
    movsd (%rax,%r8,8), %xmm1

    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq %r9, %r9            # j = 0
    movq %r14, %r10
    subq $4, %r10
    jl scalar_remainder1

vector_loop1:
    cmpq %r10, %r9
    jg scalar_remainder1

    # load v1[j..j+3]
    movq %rbx, %rax
    vmovupd (%rax,%r9,8), %ymm4
    # load v2[j..j+3]
    movq %r13, %rax
    vmovupd (%rax,%r9,8), %ymm5
    # load A[i][j..j+3]
    vmovupd (%rsi,%r9,8), %ymm6

    # compute u1i*v1 + u2i*v2
    vmulpd %ymm4, %ymm2, %ymm7
    vmulpd %ymm5, %ymm3, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%r9,8)

    addq $4, %r9
    jmp vector_loop1

scalar_remainder1:
    cmpq %r14, %r9
    jge end_inner1
scalar_loop1:
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq %rbx, %rax
    movsd (%rax,%r9,8), %xmm4   # v1[j]
    movq %r13, %rax
    movsd (%rax,%r9,8), %xmm5   # v2[j]

    movsd %xmm0, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7

    movsd (%rsi,%r9,8), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rsi,%r9,8)
    incq %r9
    cmpq %r14, %r9
    jl scalar_loop1

end_inner1:
    # rowptr += n * 8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %rsi
    incq %r8
    jmp outer1
end_outer1:

    # Step 2: x = x + beta * A^T * y + z
    # First add z to x
    movq 8(%rsp), %rdx      # x
    movq 24(%rsp), %rcx     # z
    xorq %r8, %r8
    movq %r14, %r9
    subq $4, %r9
    jl scalar_addz
vector_addz:
    cmpq %r9, %r8
    jg scalar_addz
    vmovupd (%rdx,%r8,8), %ymm0
    vmovupd (%rcx,%r8,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)
    addq $4, %r8
    jmp vector_addz
scalar_addz:
    cmpq %r14, %r8
    jge end_addz
scalar_addz_loop:
    movsd (%rdx,%r8,8), %xmm0
    movsd (%rcx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%r8,8)
    incq %r8
    cmpq %r14, %r8
    jl scalar_addz_loop
end_addz:

    # Rank-1 updates: for each j, x += beta*y[j] * A[j][:]
    movq %r15, %r8          # rowptr = A
    movq 16(%rsp), %rsi     # y
    xorq %r9, %r9           # j = 0
outer2:
    cmpq %r14, %r9
    jge end_outer2

    # t = beta * y[j]
    movsd (%rsi,%r9,8), %xmm0
    mulsd %xmm13, %xmm0
    vbroadcastsd %xmm0, %ymm2

    xorq %r10, %r10         # i = 0
    movq %r14, %r11
    subq $4, %r11
    jl scalar_remainder2
vector_loop2:
    cmpq %r11, %r10
    jg scalar_remainder2
    vmovupd (%rdx,%r10,8), %ymm4   # x[i..i+3]
    vmovupd (%r8,%r10,8), %ymm5    # A[j][i..i+3]
    vmulpd %ymm5, %ymm2, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r10,8)
    addq $4, %r10
    jmp vector_loop2
scalar_remainder2:
    cmpq %r14, %r10
    jge end_inner2
scalar_loop2:
    movsd (%rdx,%r10,8), %xmm4
    movsd (%r8,%r10,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rdx,%r10,8)
    incq %r10
    cmpq %r14, %r10
    jl scalar_loop2
end_inner2:
    # rowptr += n * 8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r8
    incq %r9
    jmp outer2
end_outer2:

    # Step 3: w = w + alpha * A * x
    movq 0(%rsp), %rdi      # w
    # x is still in rdx
    movq %r15, %r8          # rowptr = A
    xorq %r9, %r9           # i = 0
outer3:
    cmpq %r14, %r9
    jge end_outer3

    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator = 0
    vxorpd %xmm5, %xmm5, %xmm5   # scalar accumulator = 0

    xorq %r10, %r10         # j = 0
    movq %r14, %r11
    subq $4, %r11
    jl scalar_remainder3
vector_loop3:
    cmpq %r11, %r10
    jg scalar_remainder3
    vmovupd (%r8,%r10,8), %ymm2   # A[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm3   # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    addq $4, %r10
    jmp vector_loop3
scalar_remainder3:
    cmpq %r14, %r10
    jge combine3
scalar_loop3:
    movsd (%r8,%r10,8), %xmm2
    movsd (%rdx,%r10,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm5
    incq %r10
    cmpq %r14, %r10
    jl scalar_loop3
combine3:
    # horizontal reduce ymm1
    vextractf128 $1, %ymm1, %xmm0
    vaddpd %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1   # total sum

    # w[i] += alpha * sum
    mulsd %xmm12, %xmm1
    movsd (%rdi,%r9,8), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%r9,8)

    # rowptr += n * 8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r8
    incq %r9
    jmp outer3
end_outer3:

    # Restore stack and registers
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemver, .-gemver

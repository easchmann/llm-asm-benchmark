    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # incoming args:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    #   56(%rsp) = r   (7th arg, on stack, after the 6 pushes above)
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A row pointer (starts at row 0)
    movq %rcx, %rbx        # s
    movq %r9, %rbp         # p
    movq 56(%rsp), %r9     # r
    # r8 already holds q

    movq %r12, %r15
    andq $-4, %r15         # m4 = m rounded down to multiple of 4

    # ---- zero s[0..m-1] ----
    xorq %rcx, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq %r15, %rcx
    jge .Lzero_scalar
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_vec
.Lzero_scalar:
    cmpq %r12, %rcx
    jge .Lzero_done
    movq $0, (%rbx,%rcx,8)
    incq %rcx
    jmp .Lzero_scalar
.Lzero_done:

    xorq %rsi, %rsi         # i = 0
.Louter:
    cmpq %r13, %rsi
    jge .Lend

    vxorpd %ymm7, %ymm7, %ymm7   # vector accumulator for q[i]
    vxorpd %xmm8, %xmm8, %xmm8   # scalar accumulator (remainder) for q[i]

    vbroadcastsd (%r9,%rsi,8), %ymm1
    movsd (%r9,%rsi,8), %xmm9    # scalar r[i]

    xorq %rcx, %rcx             # j = 0
.Linner_vec:
    cmpq %r15, %rcx
    jge .Linner_scalar

    vmovupd (%r14,%rcx,8), %ymm2   # A[i,j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm3   # s[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm4     # A * r_i
    vaddpd %ymm4, %ymm3, %ymm3     # s += A*r_i
    vmovupd %ymm3, (%rbx,%rcx,8)

    vmovupd (%rbp,%rcx,8), %ymm5   # p[j..j+3]
    vmulpd %ymm5, %ymm2, %ymm6     # A * p
    vaddpd %ymm6, %ymm7, %ymm7     # accumulate q

    addq $4, %rcx
    jmp .Linner_vec

.Linner_scalar:
    cmpq %r12, %rcx
    jge .Linner_done

    movsd (%r14,%rcx,8), %xmm2     # A_ij
    movsd (%rbx,%rcx,8), %xmm3     # s[j]
    movsd %xmm2, %xmm4
    mulsd %xmm9, %xmm4             # A_ij * r_i
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%rcx,8)

    movsd (%rbp,%rcx,8), %xmm5     # p[j]
    mulsd %xmm2, %xmm5             # A_ij * p_j
    addsd %xmm5, %xmm8

    incq %rcx
    jmp .Linner_scalar

.Linner_done:
    vextractf128 $1, %ymm7, %xmm10
    vaddpd %xmm10, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, (%r8,%rsi,8)       # q[i] = sum

    leaq (%r14,%r12,8), %r14        # advance to next row of A

    incq %rsi
    jmp .Louter

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size bicg, .-bicg

    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12            # m
    movq %rsi, %r13            # n
    movq %rdx, %r14            # A -> current row pointer
    movq %rcx, %r15            # s
    movq %r8, %rbx             # q
    # %r9 already contains p
    movq 48(%rsp), %r10        # r

    # Zero s[0..m-1]
    movq %r15, %rax
    movq %r12, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.L_zero_vec:
    cmpq $4, %rcx
    jl .L_zero_scalar
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    subq $4, %rcx
    jmp .L_zero_vec
.L_zero_scalar:
    testq %rcx, %rcx
    jz .L_zero_done
    vmovsd %xmm0, (%rax)
    addq $8, %rax
    decq %rcx
    jmp .L_zero_scalar
.L_zero_done:

    xorq %r8, %r8              # i = 0
.L_outer:
    cmpq %r13, %r8
    jge .L_done

    vbroadcastsd (%r10,%r8,8), %ymm14   # r_i broadcast

    vxorpd %ymm13, %ymm13, %ymm13       # vector q accumulator
    vxorpd %xmm15, %xmm15, %xmm15       # scalar q tail accumulator

    movq %r9, %r11             # p pointer
    movq %r15, %rax            # s pointer
    movq %r12, %rcx            # remaining m

.L_vec:
    cmpq $4, %rcx
    jl .L_scalar

    vmovupd (%r14), %ymm0      # A[i][j..j+3]
    vmovupd (%r11), %ymm1      # p[j..j+3]

    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm13, %ymm2, %ymm13

    vmulpd %ymm14, %ymm0, %ymm3
    vmovupd (%rax), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)

    addq $32, %r14
    addq $32, %r11
    addq $32, %rax
    subq $4, %rcx
    jmp .L_vec

.L_scalar:
    testq %rcx, %rcx
    jz .L_reduce

    vmovsd (%r14), %xmm0       # a
    vmovsd (%r11), %xmm1       # p[j]

    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm15, %xmm15

    vmulsd %xmm14, %xmm0, %xmm3
    vmovsd (%rax), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)

    addq $8, %r14
    addq $8, %r11
    addq $8, %rax
    decq %rcx
    jmp .L_scalar

.L_reduce:
    # horizontal sum of ymm13 + xmm15
    vextractf128 $1, %ymm13, %xmm0
    vaddpd %xmm0, %xmm13, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm15, %xmm0, %xmm0

    vmovsd %xmm0, (%rbx,%r8,8) # q[i]

    incq %r8
    jmp .L_outer

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size bicg, .-bicg

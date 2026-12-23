.section .text
.balign 16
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

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    movq %rdi, %r13          # n
    movq %rsi, %r14          # A
    movq %rdx, %r15          # B
    movq %rcx, %r12          # tmp
    movq %r8, %rbx           # x
    movq %r9, %rbp           # y

    movapd %xmm0, %xmm8      # alpha
    movapd %xmm1, %xmm9      # beta

    # Check if AVX is supported
    movl $1, %eax
    cpuid
    testl $1<<28, %ecx       # AVX bit in ECX
    jz .no_avx_path

    # AVX path
    vzeroupper
    vmovapd %xmm8, %xmm10    # v_alpha
    vmovapd %xmm9, %xmm11    # v_beta

    testq %r13, %r13
    jle .L_done_avx

    xorl %eax, %eax          # i = 0
.L_outer_loop_avx:
    # Compute row offset for A and B
    imulq %r13, %rax, %rdi   # rdi = i * n
    # tmp[i] = alpha * (A[i] * x)
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %edx, %edx          # j = 0
.L_inner_a_avx:
    cmpq %r13, %rdx
    jge .L_inner_a_done_avx

    leaq (%r14,%rdi,8), %rsi      # A + i*n
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%rbx,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    jmp .L_inner_a_avx
.L_inner_a_done_avx:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)   # tmp[i]

    # tmp[i] += beta * (B[i] * x)
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %edx, %edx
.L_inner_b_avx:
    cmpq %r13, %rdx
    jge .L_inner_b_done_avx

    leaq (%r15,%rdi,8), %rsi      # B + i*n
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%rbx,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    jmp .L_inner_b_avx
.L_inner_b_done_avx:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmulsd %xmm11, %xmm0, %xmm0
    vaddsd (%r12,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rax,8)   # y[i]

    incq %rax
    cmpq %r13, %rax
    jl .L_outer_loop_avx

    vzeroupper
    jmp .L_done

.L_done_avx:
    vzeroupper
    jmp .L_done

.no_avx_path:
    # SSE2 path
    movapd %xmm8, %xmm10       # alpha
    movapd %xmm9, %xmm11       # beta

    testq %r13, %r13
    jle .L_done

    xorl %eax, %eax            # i = 0
.L_outer_loop_sse:
    # Compute row offset for A and B
    imulq %r13, %rax, %rdi     # rdi = i * n
    # tmp[i] = alpha * (A[i] * x)
    xorpd %xmm0, %xmm0
    xorl %edx, %edx            # j = 0
.L_inner_a_sse:
    cmpq %r13, %rdx
    jge .L_inner_a_done_sse

    leaq (%r14,%rdi,8), %rsi      # A + i*n
    movupd (%rsi,%rdx,8), %xmm1
    movupd (%rbx,%rdx,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rdx
    jmp .L_inner_a_sse
.L_inner_a_done_sse:
    haddpd %xmm0, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, (%r12,%rax,8)    # tmp[i]

    # tmp[i] += beta * (B[i] * x)
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L_inner_b_sse:
    cmpq %r13, %rdx
    jge .L_inner_b_done_sse

    leaq (%r15,%rdi,8), %rsi      # B + i*n
    movupd (%rsi,%rdx,8), %xmm1
    movupd (%rbx,%rdx,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rdx
    jmp .L_inner_b_sse
.L_inner_b_done_sse:
    haddpd %xmm0, %xmm0
    mulsd %xmm11, %xmm0
    addsd (%r12,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)    # y[i]

    incq %rax
    cmpq %r13, %rax
    jl .L_outer_loop_sse

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv

.section .text
.globl trmm
.type trmm, @function
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %rbx        # base_A
    movq %rcx, %rbp        # base_B
    movq %rdi, %r10        # m
    movq %rsi, %r11        # n
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (4 copies)

    # precompute n8 = n*8, m8 = m*8
    leaq (%r11,%r11,3), %r8      # n8 = n*8
    leaq (%r10,%r10,3), %r9      # m8 = m*8

    xorq %r12, %r12        # i = 0
    movq %rbp, %r13        # ptr_B_i = base_B

i_loop:
    cmpq %r10, %r12
    jge end_function

    # compute vector loop limit: n_vec = n & ~3
    movq %r11, %rdi
    andq $-4, %rdi         # rdi = n_vec

    # compute initial pointers for k = i+1
    # rax = i*8
    movq %r12, %rax
    salq $3, %rax          # rax = i*8

    # rcx = (i+1)*m8
    leaq 1(%r12), %rcx
    imulq %r9, %rcx        # rcx = (i+1)*m8

    # r14 = initial_ptr_A_ki = base_A + rcx + rax
    leaq (%rbx,%rcx), %r14
    addq %rax, %r14

    # rdx = (i+1)*n8
    leaq 1(%r12), %rdx
    imulq %r8, %rdx        # rdx = (i+1)*n8

    # r15 = initial_ptr_B_k = base_B + rdx
    leaq (%rbp,%rdx), %r15

    # j vector loop
    xorq %rax, %rax        # j = 0

j_vec_loop:
    cmpq %rdi, %rax
    jge j_vec_end

    # load accumulator
    vmovupd (%r13,%rax,8), %ymm1

    # k loop
    movq %r14, %rdx        # current_ptr_A
    movq %r15, %rcx        # current_ptr_B
    leaq 1(%r12), %rsi     # k = i+1

k_loop:
    cmpq %r10, %rsi
    jge k_loop_end

    vbroadcastsd (%rdx), %ymm2
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4   # ymm4 = ymm2 * ymm3
    vaddpd %ymm4, %ymm1, %ymm1   # ymm1 += ymm4

    addq %r9, %rdx
    addq %r8, %rcx
    incq %rsi
    jmp k_loop

k_loop_end:
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)

    addq $4, %rax
    jmp j_vec_loop

j_vec_end:
    # scalar remainder loop
j_scalar_loop:
    cmpq %r11, %rax
    jge j_scalar_end

    vmovsd (%r13,%rax,8), %xmm1

    movq %r14, %rdx
    movq %r15, %rcx
    leaq 1(%r12), %rsi

k_scalar_loop:
    cmpq %r10, %rsi
    jge k_scalar_end

    vmovsd (%rdx), %xmm2
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1

    addq %r9, %rdx
    addq %r8, %rcx
    incq %rsi
    jmp k_scalar_loop

k_scalar_end:
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)

    incq %rax
    jmp j_scalar_loop

j_scalar_end:
    # next i
    incq %r12
    addq %r8, %r13       # ptr_B_i += n8
    jmp i_loop

end_function:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmm, .-trmm

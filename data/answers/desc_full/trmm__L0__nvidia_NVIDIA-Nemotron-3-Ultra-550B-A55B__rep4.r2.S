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

    # Arguments (System V AMD64 ABI):
    #   m      = %rdi
    #   n      = %rsi
    #   alpha  = %xmm0
    #   A      = %rdx
    #   B      = %rcx
    movq %rdi, %r10        # r10 = m
    movq %rsi, %r11        # r11 = n
    movq %rdx, %rbx        # rbx = base_A
    movq %rcx, %rbp        # rbp = base_B
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (4 copies)

    # precompute n8 = n*8, m8 = m*8
    movq %r11, %r8
    salq $3, %r8           # r8 = n8 = n*8
    movq %r10, %r9
    salq $3, %r9           # r9 = m8 = m*8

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

.p2align 4
j_vec_loop:
    cmpq %rdi, %rax
    jge j_vec_end

    # load accumulator (B[i][j:j+4])
    vmovupd (%r13,%rax,8), %ymm1

    # k loop
    movq %r14, %rdx        # current_ptr_A
    movq %r15, %rcx        # current_ptr_B
    leaq 1(%r12), %rsi     # k = i+1

.p2align 4
k_loop:
    cmpq %r10, %rsi
    jge k_loop_end

    vbroadcastsd (%rdx), %ymm2       # broadcast A[k][i]
    vmovupd (%rcx,%rax,8), %ymm3     # load B[k][j:j+4]
    vmulpd %ymm2, %ymm3, %ymm4       # ymm4 = A[k][i] * B[k][j:j+4]
    vaddpd %ymm4, %ymm1, %ymm1       # accumulate

    addq %r9, %rdx       # next row of A (same column i)
    addq %r8, %rcx       # next row of B
    incq %rsi
    jmp k_loop

k_loop_end:
    vmulpd %ymm0, %ymm1, %ymm1       # multiply by alpha
    vmovupd %ymm1, (%r13,%rax,8)     # store B[i][j:j+4]

    addq $4, %rax
    jmp j_vec_loop

j_vec_end:
    # scalar remainder loop
.p2align 4
j_scalar_loop:
    cmpq %r11, %rax
    jge j_scalar_end

    vmovsd (%r13,%rax,8), %xmm1      # load B[i][j]

    movq %r14, %rdx
    movq %r15, %rcx
    leaq 1(%r12), %rsi

.p2align 4
k_scalar_loop:
    cmpq %r10, %rsi
    jge k_scalar_end

    vmovsd (%rdx), %xmm2             # load A[k][i]
    vmovsd (%rcx,%rax,8), %xmm3      # load B[k][j]
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1

    addq %r9, %rdx
    addq %r8, %rcx
    incq %rsi
    jmp k_scalar_loop

k_scalar_end:
    vmulsd %xmm0, %xmm1, %xmm1       # multiply by alpha (low 64 bits of xmm0)
    vmovsd %xmm1, (%r13,%rax,8)      # store B[i][j]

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

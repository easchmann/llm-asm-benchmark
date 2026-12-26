.section .text
.global trmv
.type trmv, @function
trmv:
    # RDI = n
    # RSI = L
    # RDX = x
    # RCX = y

    testq %rdi, %rdi
    jle .L_return

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14     # n
    movq %rsi, %r15     # L
    movq %rdx, %r12     # x
    movq %rcx, %r13     # y

    xorl %edi, %edi     # i = 0

.L_outer_loop:
    # Calculate &L[i*n]
    movq %rdi, %rax
    imulq %r14, %rax    # rax = i * n
    leaq (%r15,%rax,8), %rbp  # rbp = L_row_i

    # Initialize sum = 0
    vxorpd %xmm4, %xmm4, %xmm4  # xmm4 = scalar sum

    xorl %esi, %esi     # j = 0
    movq %rdi, %r8      # r8 = limit = i

    # Check if we have at least 4 elements for vectorization
    leaq 4(%rsi), %r9
    cmpq %r8, %r9
    jg .L_scalar_loop   # i < 4, skip vectorized part

.L_vec_loop:
    # Load 4 doubles from L and x
    vmovupd (%rbp,%rsi,8), %ymm0
    vmovupd (%r12,%rsi,8), %ymm1
    # Multiply and accumulate
    vfmadd231pd %ymm1, %ymm0, %ymm4

    addq $4, %rsi
    leaq 4(%rsi), %r9
    cmpq %r8, %r9
    jle .L_vec_loop

    # Horizontal reduction of ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    # xmm4[0] now contains the sum of all 4 elements

.L_scalar_loop:
    cmpq %r8, %rsi
    jg .L_store_result

    # Process 2 elements at a time
    leaq 2(%rsi), %r9
    cmpq %r8, %r9
    jg .L_last_element

.L_two_loop:
    vmovupd (%rbp,%rsi,8), %xmm0   # L[i][j], L[i][j+1]
    vmovupd (%r12,%rsi,8), %xmm1   # x[j], x[j+1]
    vmulpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    addq $2, %rsi
    leaq 2(%rsi), %r9
    cmpq %r8, %r9
    jle .L_two_loop

.L_last_element:
    cmpq %r8, %rsi
    jg .L_store_result
    # Process final element if odd count
    vmovsd (%rbp,%rsi,8), %xmm0
    vmovsd (%r12,%rsi,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4

.L_store_result:
    vmovsd %xmm4, (%r13,%rdi,8)

    incq %rdi
    cmpq %r14, %rdi
    jl .L_outer_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
.L_return:
    ret
.size trmv, .-trmv

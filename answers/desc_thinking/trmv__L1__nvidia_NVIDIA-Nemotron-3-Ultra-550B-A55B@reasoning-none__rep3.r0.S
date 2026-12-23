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
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = vec_sum (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = vec_sum (next 4)
    vxorpd %ymm2, %ymm2, %ymm2  # ymm2 = vec_sum
    vxorpd %ymm3, %ymm3, %ymm3  # ymm3 = vec_sum
    xorpd %xmm4, %xmm4          # xmm4 = scalar sum

    xorl %esi, %esi     # j = 0
    movq %rdi, %r8      # r8 = limit = i

    # Process full vectors (4 doubles each) while j+15 <= limit
    leaq 16(%rsi), %r9
    cmpq %r8, %r9
    jg .L_scalar_loop   # i < 16, skip vectorized part

.L_vec_loop:
    # Load 4 vectors from L
    vmovupd (%rbp,%rsi,8), %ymm4
    vmovupd 32(%rbp,%rsi,8), %ymm5
    vmovupd 64(%rbp,%rsi,8), %ymm6
    vmovupd 96(%rbp,%rsi,8), %ymm7
    # Load 4 vectors from x
    vmovupd (%r12,%rsi,8), %ymm8
    vmovupd 32(%r12,%rsi,8), %ymm9
    vmovupd 64(%r12,%rsi,8), %ymm10
    vmovupd 96(%r12,%rsi,8), %ymm11
    # Multiply and accumulate
    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm9, %ymm5, %ymm1
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3

    addq $16, %rsi
    leaq 16(%rsi), %r9
    cmpq %r8, %r9
    jle .L_vec_loop

    # Horizontal reduction of vector accumulators
    vextractf128 $1, %ymm0, %xmm5
    vaddpd %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4  # add to scalar sum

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

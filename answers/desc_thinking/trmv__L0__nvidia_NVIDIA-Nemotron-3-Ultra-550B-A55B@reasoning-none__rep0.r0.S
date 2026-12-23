.global trmv
.text
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save n in r12
    movq %rdi, %r12

    # r13 = y
    movq %rcx, %r13
    # r14 = x
    movq %rdx, %r14
    # r15 = L
    movq %rsi, %r15

    # Zero y
    xorq %rax, %rax
    pxor %xmm0, %xmm0
    testq %r12, %r12
    jz .L_done

    # Vectorized zeroing
    movq %r12, %rax
    shrq $3, %rax
    testq %rax, %rax
    jz .L_zero_scalar
.L_zero_vec:
    vmovupd %ymm0, (%r13)
    addq $32, %r13
    decq %rax
    jnz .L_zero_vec
.L_zero_scalar:
    movq %r12, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .L_zero_done
.L_zero_scalar_loop:
    vmovsd %xmm0, (%r13)
    addq $8, %r13
    decq %rax
    jnz .L_zero_scalar_loop
.L_zero_done:

    # Restore pointers
    movq %rcx, %r13  # y
    movq %rdx, %r14  # x
    movq %rsi, %r15  # L

    # Main loop: i from 0 to n-1
    xorq %rax, %rax          # i = 0
.L_outer:
    cmpq %r12, %rax
    jge .L_done

    # Compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    pxor %xmm0, %xmm0        # sum = 0
    vmovsd %xmm0, (%r13,%rax,8)  # y[i] = 0 (will be overwritten)

    # Vectorized inner loop: process 4 elements per iteration
    movq %rax, %rbx          # j = 0
    leaq (%r15,%rax,8), %r8  # r8 = L + i*n
    imulq %r12, %r8          # r8 = L + i*n*8
    shrq $3, %r8             # r8 = i*n (index, not byte offset)
    leaq (%r15,%r8,8), %r8   # r8 = L + i*n*8 (base pointer for row i)

    # Check if we have at least 4 elements
    leaq 4(%rbx), %rcx
    cmpq %rax, %rcx
    jg .L_inner_scalar_start

.L_inner_vec:
    # Load 4 elements from L row i
    vmovupd (%r8,%rbx,8), %ymm1
    # Load 4 elements from x
    vmovupd (%r14,%rbx,8), %ymm2
    # Multiply
    vmulpd %ymm2, %ymm1, %ymm1
    # Horizontal add
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    # Add to sum
    vaddsd %xmm1, %xmm0, %xmm0

    addq $4, %rbx
    leaq 4(%rbx), %rcx
    cmpq %rax, %rcx
    jle .L_inner_vec

.L_inner_scalar_start:
    cmpq %rax, %rbx
    jg .L_inner_done
.L_inner_scalar:
    vmovsd (%r8,%rbx,8), %xmm1
    vmulsd (%r14,%rbx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rbx
    cmpq %rax, %rbx
    jle .L_inner_scalar

.L_inner_done:
    # Store result
    vmovsd %xmm0, (%r13,%rax,8)

    incq %rax
    jmp .L_outer

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

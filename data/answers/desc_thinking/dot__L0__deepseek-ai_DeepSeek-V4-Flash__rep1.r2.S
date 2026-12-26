    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n, rdx = x, rsi = y
    # Returns in xmm0

    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0.0

    # Check alignment for AVX2 (32-byte alignment)
    mov %rsi, %rax
    and $31, %eax
    test %eax, %eax
    jnz .scalar_init
    mov %rdx, %rax
    and $31, %eax
    test %eax, %eax
    jnz .scalar_init

.aligned_loop:
    # Both pointers are 32-byte aligned
    cmp $8, %rdi                  # need at least 8 elements for AVX2
    jl .scalar_loop

    vxorpd %ymm1, %ymm1, %ymm1    # vector accumulator
    mov %rdi, %r8                 # save original count

.vector_loop:
    vmovupd (%rsi), %ymm2         # load 4 x[i]
    vmovupd (%rdx), %ymm3         # load 4 y[i]
    vmulpd %ymm3, %ymm2, %ymm4    # x[i] * y[i]
    vaddpd %ymm4, %ymm1, %ymm1    # accumulate

    sub $4, %rdi
    add $32, %rsi
    add $32, %rdx
    cmp $4, %rdi
    jge .vector_loop

    # Combine vector accumulator into scalar sum
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Handle remaining elements
    cmp $0, %rdi
    je .done

.scalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    dec %rdi
    add $8, %rsi
    add $8, %rdx
    jnz .scalar_loop
    jmp .done

.scalar_init:
    # Process scalar until pointers are aligned
    test $7, %rsi
    jnz .scalar_step
    test $7, %rdx
    jz .aligned_loop

.scalar_step:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    dec %rdi
    add $8, %rsi
    add $8, %rdx
    test $7, %rsi
    jnz .scalar_step
    test $7, %rdx
    jnz .scalar_step
    jmp .aligned_loop

.done:
    ret
    .size dot, .-dot

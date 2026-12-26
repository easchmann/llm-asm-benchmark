    .text
    .globl axpy
    .type axpy, @function
axpy:
    endbr64

    # Arguments (System V ABI):
    # %rdi = n
    # %xmm0 = a (double scalar)
    # %rsi = x pointer
    # %rdx = y pointer

    # We will use AVX2 (256-bit) to process 4 doubles per iteration.
    # This keeps our register usage safe and simple, avoiding FMA
    # width conflicts and register clobbering bugs.
    
    # Broadcast 'a' across all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Prepare counter
    movq %rdi, %rcx
    
    # Check if we have enough elements for 4-wide vector processing
    cmpq $4, %rcx
    jl .remainder_loop

    .p2align 4
.vector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # ymm2 = ymm1 * ymm0 + ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2

    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    
    cmpq $4, %rcx
    jge .vector_loop

    testq %rcx, %rcx
    jle .done

.remainder_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    testq %rcx, %rcx
    jg .remainder_loop

.done:
    ret

.size axpy, .-axpy

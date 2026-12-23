    .text
    .globl axpy
axpy:
    // Arguments:
    // %rdi: long n
    // %xmm0: double a
    // %rsi: const double *x
    // %rdx: double *y

    // Broadcast 'a' to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    // Calculate end address of y: rdx = y + n * 8
    // We use rax as a temporary for the address calculation
    movq %rdi, %rax
    salq $3, %rax
    addq %rdx, %rax

    // Check if we have at least 4 elements to process
    cmpq $4, %rdi
    jl .L_scalar

    // Calculate the vector limit: rdx_end_vec = (y + n) & ~31
    // This is the first address that doesn't have 32 bytes of valid data before it
    movq %rax, %rcx
    andq $-32, %rcx

.L_vec_loop:
    // Check if we have reached the vector limit
    cmpq %rcx, %rdx
    jge .L_vec_done

    // Load 4 doubles from x and y
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3

    // Perform calculation: y = a * x + y
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2

    // Store result back to y
    vmovupd %ymm2, (%rdx)

    // Increment pointers
    addq $32, %rsi
    addq $32, %rdx

    jmp .L_vec_loop

.L_vec_done:
    // Zero out upper bits of AVX registers (avoiding AVX-SSE transition penalties)
    vzeroupper

.L_scalar:
    // Process remaining elements
.L_scalar_loop:
    cmpq %rax, %rdx
    jge .L_done

    // Load elements
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3

    // Calculate: y = a * x + y
    mulsd %xmm0, %xmm2
    addsd %xmm3, %xmm2

    // Store result
    movsd %xmm2, (%rdx)

    // Increment pointers
    addq $8, %rsi
    addq $8, %rdx

    jmp .L_scalar_loop

.L_done:
    ret

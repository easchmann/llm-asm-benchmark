    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi: long n
    #   xmm0: double a
    #   rsi: const double *x
    #   rdx: double *y
    
    # Broadcast 'a' to all elements of a ymm register
    vbroadcastsd ymm1, xmm0

    # Process 8 doubles at a time using AVX
.L8_loop:
    cmp rdi, 8
    jl .L1_leftover

    vmovupd ymm2, 0(%rsi)      # Load x[i..i+7]
    vmulpd ymm2, ymm2, ymm1    # Multiply by a
    vaddpd ymm2, ymm2, 0(%rdx) # Add y[i..i+7]
    vmovupd 0(%rdx), ymm2      # Store result

    add rdi, -8
    add rsi, 64
    add rdx, 64
    jmp .L8_loop

.L1_leftover:
    # Process remaining elements one by one
    test rdi, rdi
    jz .L_done

.L1_loop:
    vmovsd xmm2, 0(%rsi)  # Load x[i]
    vmulsd xmm2, xmm2, xmm0 # Multiply by a
    vaddsd xmm2, xmm2, 0(%rdx) # Add y[i]
    vmovsd 0(%rdx), xmm2  # Store result

    add rdi, -1
    add rsi, 8
    add rdx, 8
    jnz .L1_loop

.L_done:
    # Clear the upper 128 bits of ymm registers to avoid AVX-SSE transition penalties
    vzeroupper
    
    ret
    .size axpy, .-axpy

.globl scal
.text
scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    # Broadcast a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Save original n and compute counts
    movq %rdi, %rcx       # rcx = n (original)
    
    # Compute vector loop count: n / 4
    movq %rdi, %rax
    shrq $2, %rax         # rax = n / 4
    
    # Compute tail count: n % 4
    andq $3, %rdi         # rdi = n % 4

    # Vector loop - process 4 doubles at a time
    testq %rax, %rax
    jz .tail_loop         # If no full vectors, skip to tail

.vector_loop:
    vmovupd (%rsi), %ymm1     # Load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1 # Multiply by a
    vmovupd %ymm1, (%rsi)     # Store back
    addq $32, %rsi            # Advance pointer by 32 bytes (4 doubles)
    decq %rax
    jnz .vector_loop

.tail_loop:
    testq %rdi, %rdi
    jz .done              # If no tail elements, done

.tail_loop_body:
    movsd (%rsi), %xmm1   # Load 1 double
    mulsd %xmm0, %xmm1    # Multiply by a
    movsd %xmm1, (%rsi)   # Store back
    addq $8, %rsi         # Advance pointer by 8 bytes (1 double)
    decq %rdi
    jnz .tail_loop_body

.done:
    ret

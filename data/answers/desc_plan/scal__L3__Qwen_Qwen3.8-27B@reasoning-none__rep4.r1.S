    .section .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x (pointer to array)

    # We will use:
    #   %rdi: remaining count
    #   %rsi: current pointer (will be incremented)
    #   %xmm0: scalar 'a'
    #   %ymm1: for vector loads/mults
    #   %ymm0: broadcast of 'a' for main loop

    # Broadcast 'a' to 256-bit YMM register for the main loop
    vbroadcastsd %xmm0, %ymm0

    # Main loop: process 4 doubles at a time
    # Loop while n >= 4
.Lmain:
    cmpq $4, %rdi
    jl .Ltail

    # Load 4 doubles (32 bytes)
    vmovupd (%rsi), %ymm1

    # Multiply each by 'a'
    vmulpd %ymm0, %ymm1, %ymm1

    # Store back
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes, decrement count by 4
    addq $32, %rsi
    subq $4, %rdi

    jmp .Lmain

.Ltail:
    # Handle remaining 0-3 elements with scalar operations
    testq %rdi, %rdi
    jz .Ldone

.Ltail_loop:
    # Load one double
    movsd (%rsi), %xmm1

    # Multiply by 'a' (in %xmm0)
    mulsd %xmm0, %xmm1

    # Store back
    movsd %xmm1, (%rsi)

    # Advance pointer by 8 bytes, decrement count
    addq $8, %rsi
    decq %rdi

    jnz .Ltail_loop

.Ldone:
    # Restore XMM state if needed (not required per System V for XMM0-7, 
    # but we clobbered xmm0, xmm1, ymm0, ymm1 - which are caller-saved, so OK)
    ret
    .size scal, .-scal

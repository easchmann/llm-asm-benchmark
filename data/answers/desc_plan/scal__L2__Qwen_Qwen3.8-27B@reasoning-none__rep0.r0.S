    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x (pointer to double array)
    
    # Save counter in %rcx
    movq    %rdi, %rcx
    
    # Broadcast scalar a to %ymm1 (256-bit)
    # %xmm0 contains a in the low 64 bits
    vbroadcastsd %xmm0, %ymm1
    
    # Main vector loop: process 4 doubles at a time
.L_main_loop:
    cmpq    $4, %rcx
    jl      .L_tail_loop   # If remaining < 4, go to tail
    
    # Load 4 doubles
    vmovupd (%rsi), %ymm0
    
    # Multiply by scalar
    vmulpd  %ymm1, %ymm0, %ymm0
    
    # Store back
    vmovupd %ymm0, (%rsi)
    
    # Update pointer and counter
    addq    $32, %rsi
    subq    $4, %rcx
    
    jmp     .L_main_loop

.L_tail_loop:
    cmpq    $0, %rcx
    je      .L_done
    
    # Load one double
    movsd   (%rsi), %xmm0
    
    # Multiply by scalar (lower 64 bits of %ymm1 contains a)
    mulsd   %xmm1, %xmm0
    
    # Store back
    movsd   %xmm0, (%rsi)
    
    # Update pointer and counter
    addq    $8, %rsi
    decq    %rcx
    
    jmp     .L_tail_loop

.L_done:
    ret
    .size scal, .-scal

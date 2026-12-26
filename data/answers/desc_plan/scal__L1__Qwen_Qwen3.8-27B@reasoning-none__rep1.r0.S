    .section .text
    .globl scal
    .type scal, @function

scal:
    # rdi: n
    # xmm0: a
    # rsi: x (pointer)
    
    # Move n to rcx for loop counting
    movq    %rdi, %rcx
    # rsi already has x pointer
    # xmm0 already has a
    
    # Broadcast a to ymm1 for use in vector loop
    # Actually, we can broadcast once before the loop since a is constant
    vbroadcastsd  %xmm0, %ymm1
    
    # Vector loop: process 4 doubles at a time while rcx >= 4
    # We need to handle the case where rcx < 4 separately
    
    # First, check if we have at least 4 elements
    # If not, skip to scalar tail
    
    # Let's do: while (rcx >= 4) { vector op; rcx -= 4; rsi += 32; }
    # Then handle remaining 0-3 elements in scalar tail
    
    # Check if rcx < 4
    cmpq    $4, %rcx
    jl      .Ltail       # If rcx < 4, go to tail
    
    .Lvec_loop:
    # Load 4 doubles from [rsi] into ymm0 (unaligned)
    vmovupd   (%rsi), %ymm0
    
    # Multiply by ymm1 (which has a broadcast)
    vmulpd    %ymm1, %ymm0
    
    # Store back to [rsi]
    vmovupd   %ymm0, (%rsi)
    
    # Advance pointer by 32 bytes
    addq      $32, %rsi
    
    # Decrement count by 4
    subq      $4, %rcx
    
    # Check if we still have at least 4 elements
    cmpq      $4, %rcx
    jge       .Lvec_loop
    
    # At this point, rcx is between 0 and 3
    .Ltail:
    # Handle remaining elements (0 to 3) in scalar fashion
    # If rcx == 0, we're done
    # If rcx >= 1, process one element
    # If rcx >= 2, process another
    # If rcx >= 3, process another
    
    # We can use a simple loop or unroll
    # Since max is 3, unroll for efficiency
    
    # Process element 0 if rcx >= 1
    cmpq      $1, %rcx
    jl      .Ldone
    # Load double at [rsi]
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    # Process element 1 if rcx >= 1 (original count >= 2)
    cmpq      $1, %rcx
    jl      .Ldone
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    # Process element 2 if rcx >= 1 (original count >= 3)
    cmpq      $1, %rcx
    jl      .Ldone
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    .Ldone:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits

    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)
    
    # Save callee-saved registers we'll use
    push   %rbx
    push   %r12
    
    # rbx = n, r12 = x pointer
    mov    %rdi, %rbx
    mov    %rsi, %r12
    
    # Broadcast scalar a into all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 elements at a time (32 bytes)
    mov    %rbx, %rax
    shr    $2, %rax          # rax = n / 4
    mov    %rbx, %rcx
    and    $3, %rcx          # rcx = n % 4 (remainder)
    
    test   %rax, %rax
    jz     .Lremainder       # if n < 4, skip main loop
    
    # Main loop: process 4 doubles at a time
    xor    %edx, %edx        # index counter
.Lloop:
    vmovupd (%r12,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rdx,8)
    add    $4, %rdx
    dec    %rax
    jnz    .Lloop
    
    # After main loop, rdx points to where the main loop ended
    # Note: if we had a remainder, rdx already points past the main loop elements
    jmp    .Lcheck_remainder
    
.Lremainder:
    # No main loop executed, so index starts at 0
    xor    %edx, %edx
    
.Lcheck_remainder:
    # Handle remaining 0-3 elements
    test   %rcx, %rcx
    jz     .Ldone
    
    # Process remaining elements one by one
    # rcx = number of remaining elements, rdx = starting index
.Lrem_loop:
    movsd  (%r12,%rdx,8), %xmm1
    mulsd  %xmm0, %xmm1      # multiply scalar (low lane of ymm0)
    movsd  %xmm1, (%r12,%rdx,8)
    inc    %rdx
    dec    %rcx
    jnz    .Lrem_loop
    
.Ldone:
    # Restore callee-saved registers
    pop    %r12
    pop    %rbx
    vzeroupper              # avoid AVX-SSE transition penalties
    ret
    .size scal, .-scal

    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)
    
    # Prologue: save callee-saved registers we'll use
    push   %rbx
    push   %r12
    push   %r13
    
    # Use r12 = n, r13 = x pointer
    mov    %rdi, %r12
    mov    %rsi, %r13
    
    # Broadcast scalar a into all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 elements at a time (32 bytes)
    mov    %r12, %rax
    shr    $2, %rax          # rax = n / 4
    and    $3, %r12          # r12 = n % 4 (remainder)
    
    test   %rax, %rax
    jz     .Lremainder       # if n < 4, skip main loop
    
    # Main loop: process 4 doubles at a time
    xor    %ecx, %ecx
.Lloop:
    vmovupd (%r13,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rcx,8)
    add    $4, %rcx
    dec    %rax
    jnz    .Lloop
    
.Lremainder:
    # Handle remaining 0-3 elements
    test   %r12, %r12
    jz     .Ldone
    
    # Process remaining elements one by one
    mov    $0, %ecx
.Lrem_loop:
    movsd  (%r13,%rcx,8), %xmm1
    mulsd  %xmm0, %xmm1      # multiply scalar (low lane of ymm0)
    movsd  %xmm1, (%r13,%rcx,8)
    inc    %rcx
    dec    %r12
    jnz    .Lrem_loop
    
.Ldone:
    # Restore callee-saved registers
    pop    %r13
    pop    %r12
    pop    %rbx
    vzeroupper              # avoid AVX-SSE transition penalties
    ret
    .size scal, .-scal

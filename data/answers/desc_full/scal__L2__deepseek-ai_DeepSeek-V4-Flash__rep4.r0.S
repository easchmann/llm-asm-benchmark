.globl scal
.text

scal:
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)
    
    # Save used registers
    push %rbx
    push %r12
    push %r13
    
    # Copy arguments since we'll modify
    mov %rdi, %rcx          # n → rcx (loop counter)
    mov %rsi, %r8           # x → r8 (base pointer)
    
    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 elements per iteration (256-bit YMM)
    mov %rcx, %rax
    shr $2, %rax            # number of 4-element groups
    test %rax, %rax
    jz .Lscalar_loop        # if less than 4 elements
    
    # Vectorized loop for 4-element chunks
.Lvector_loop:
    vmovupd (%r8), %ymm1    # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1  # multiply by scalar
    vmovupd %ymm1, (%r8)    # store back
    add $32, %r8            # advance by 4 doubles (32 bytes)
    dec %rax
    jnz .Lvector_loop
    
    # Handle remainder (0-3 elements)
.Lscalar_loop:
    and $3, %ecx            # remainder count
    test %rcx, %rcx
    jz .Ldone               # if no remainder, done
    
.Lrem_loop:
    movsd (%r8), %xmm1      # load 1 double
    mulsd %xmm0, %xmm1      # multiply by scalar
    movsd %xmm1, (%r8)      # store back
    add $8, %r8             # advance by 1 double
    dec %rcx
    jnz .Lrem_loop
    
.Ldone:
    # Restore saved registers
    pop %r13
    pop %r12
    pop %rbx
    ret

    .text
    .globl scal

scal:
    # rdi = n (number of elements, >= 1)
    # xmm0 = a (scalar multiplier)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Use rcx as element counter
    mov %rdi, %rcx
    
    # Process 4 elements at a time
.Lloop_4:
    cmp $4, %rcx
    jl .Lloop_1
    
    # Load 4 doubles (32 bytes)
    vmovupd (%rsi), %ymm2
    
    # Multiply by broadcasted scalar
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store 4 doubles back
    vmovupd %ymm2, (%rsi)
    
    # Advance to next 4 elements
    add $32, %rsi
    sub $4, %rcx
    jmp .Lloop_4
    
    # Process remaining elements (0-3) one at a time
.Lloop_1:
    cmp $0, %rcx
    jle .Lend
    
    # Load one double
    movsd (%rsi), %xmm2
    
    # Multiply by scalar
    mulsd %xmm0, %xmm2
    
    # Store result back
    movsd %xmm2, (%rsi)
    
    # Advance to next element
    add $8, %rsi
    dec %rcx
    jmp .Lloop_1
    
.Lend:
    ret

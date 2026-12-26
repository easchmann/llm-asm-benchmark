.text
.globl scal

scal:
    # rdi = n, xmm0 = a, rsi = x
    # Compute: x[i] = a * x[i] for i = 0 to n-1
    
    test %rdi, %rdi
    jle .done
    
    # Broadcast scalar a to all 4 positions in ymm0 for vectorized multiplication
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize: rax = byte offset, rcx = remaining element count
    xor %rax, %rax
    mov %rdi, %rcx
    
.loop_4:
    # Process 4 elements at a time while at least 4 remain
    cmp $4, %rcx
    jl .loop_1
    
    vmovupd (%rsi, %rax, 1), %ymm1      # Load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm1          # Multiply by a
    vmovupd %ymm1, (%rsi, %rax, 1)      # Store back
    
    add $32, %rax                        # Move to next 4 elements (32 bytes)
    sub $4, %rcx
    jmp .loop_4
    
.loop_1:
    # Process remaining 1-3 elements
    test %rcx, %rcx
    jz .done
    
    movsd (%rsi, %rax, 1), %xmm1        # Load 1 double
    mulsd %xmm0, %xmm1                  # Multiply by a
    movsd %xmm1, (%rsi, %rax, 1)        # Store back
    
    add $8, %rax                         # Move to next element (8 bytes)
    dec %rcx
    jmp .loop_1
    
.done:
    ret

.text
.globl scal

scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)
    
    # Check if n > 0
    test %rdi, %rdi
    jz .done
    
    # Broadcast scalar to all 4 slots of ymm1
    # Store double to stack, then broadcast from memory
    sub $8, %rsp
    movsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm1
    add $8, %rsp
    
    # Calculate number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    # If no complete chunks, skip to remainder loop
    test %rax, %rax
    jz .remainder_start
    
    # Main loop: process 4 elements at a time
.loop_avx2:
    vmovupd (%rsi), %ymm2    # Load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2  # Multiply by scalar
    vmovupd %ymm2, (%rsi)    # Store result
    
    add $32, %rsi            # Advance pointer by 32 bytes (4 * 8)
    dec %rax                 # Decrement chunk counter
    jnz .loop_avx2
    
.remainder_start:
    # Calculate number of remaining elements (n mod 4)
    mov %rdi, %rcx
    and $3, %rcx
    
    # If no remaining elements, we're done
    jz .done
    
    # Process remaining 1-3 elements one at a time
.loop_scalar:
    movsd (%rsi), %xmm2      # Load one double
    mulsd %xmm0, %xmm2       # Multiply by scalar
    movsd %xmm2, (%rsi)      # Store result
    
    add $8, %rsi             # Advance pointer by 8 bytes
    dec %rcx                 # Decrement element counter
    jnz .loop_scalar
    
.done:
    ret

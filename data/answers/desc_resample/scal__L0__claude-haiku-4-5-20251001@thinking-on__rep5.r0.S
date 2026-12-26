.text
.globl scal
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Broadcast the scalar to a YMM register (4 copies of a)
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    # Main loop: process 4 doubles at a time
.main_loop:
    test %rax, %rax
    jz .remainder
    
    # Load 4 doubles
    vmovupd (%rsi), %ymm1
    
    # Multiply by scalar (broadcast)
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back
    vmovupd %ymm1, (%rsi)
    
    # Move to next 4 doubles (32 bytes)
    add $32, %rsi
    dec %rax
    jnz .main_loop
    
.remainder:
    # Process remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax
    
.scalar_loop:
    test %rax, %rax
    jz .done
    
    # Load one double
    movsd (%rsi), %xmm1
    
    # Multiply by scalar
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi)
    
    # Move to next double (8 bytes)
    add $8, %rsi
    dec %rax
    jnz .scalar_loop
    
.done:
    ret

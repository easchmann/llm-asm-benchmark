.globl scal
.section .text

scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier, double)
    # rsi = x (pointer to array of doubles)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Use AVX2 to process 4 doubles at a time where possible
    # Each double is 8 bytes, so we can load/store 32 bytes (4 doubles) with ymm registers
    
    # Broadcast the scalar 'a' to all elements of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Calculate how many complete 4-double chunks we can process
    mov %rdi, %rax
    shr $2, %rax          # rax = n / 4 (number of 4-double chunks)
    
    # Process 4 doubles at a time
    test %rax, %rax
    jz .remainder
    
    xor %rcx, %rcx        # rcx = element counter
    
.loop_4:
    # Load 4 doubles from x
    vmovupd (%rsi, %rcx, 8), %ymm2
    
    # Multiply by the scalar
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store back to x
    vmovupd %ymm2, (%rsi, %rcx, 8)
    
    # Move to next chunk (4 elements)
    add $4, %rcx
    cmp %rax, %rcx
    jl .loop_4
    
.remainder:
    # Handle remaining elements (0-3)
    # Calculate remaining count: n % 4
    mov %rdi, %rax
    and $3, %rax          # rax = n % 4
    
    # rcx contains the number of elements already processed
    # Process remaining doubles one by one
    test %rax, %rax
    jz .done
    
    xor %rdx, %rdx        # rdx = counter for remaining elements
    
.loop_1:
    # Load one double from x[rcx + rdx]
    movsd (%rsi, %rcx, 8), %xmm2
    
    # Multiply by scalar
    mulsd %xmm0, %xmm2
    
    # Store back
    movsd %xmm2, (%rsi, %rcx, 8)
    
    # Move to next element
    inc %rcx
    inc %rdx
    cmp %rax, %rdx
    jl .loop_1
    
.done:
    ret

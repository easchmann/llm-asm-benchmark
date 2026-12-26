# scal: x = a * x
# Computes element-wise scalar multiplication: x[i] *= a for all i
# rdi = n (number of elements)
# xmm0 = a (scalar double)
# rsi = x (array of n doubles, modified in-place)

.globl scal
scal:
    # Return immediately if n <= 0
    test %rdi, %rdi
    jle .Lend
    
    # Broadcast the scalar to all 4 lanes of a 256-bit register
    # ymm1 = [a, a, a, a] (four 64-bit doubles)
    vmovddup %xmm0, %ymm1
    
    xor %rax, %rax  # rax = byte offset counter (starts at 0)
    
    # Convert element count to byte count
    mov %rdi, %rcx
    shl $3, %rcx    # rcx = n * 8 (multiply by sizeof(double))
    
    # Calculate byte offset of the last full 4-element (32-byte) block
    mov %rcx, %r8
    and $-32, %r8   # r8 = rcx rounded down to multiple of 32
    
    # Skip vector loop if fewer than 4 elements
    cmp %rax, %r8
    jle .Lscalar_start
    
    # Vector loop: process 4 doubles (32 bytes) per iteration
.Lvec_loop:
    # Load 4 doubles from x[rax/8 : rax/8 + 4]
    vmovupd (%rsi, %rax), %ymm2
    
    # Multiply each double by the scalar (broadcast in ymm1)
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store results back to x
    vmovupd %ymm2, (%rsi, %rax)
    
    # Advance by 32 bytes (4 doubles)
    add $32, %rax
    
    # Continue loop if more 4-element blocks exist
    cmp %rax, %r8
    jg .Lvec_loop
    
    # Scalar loop: process remaining 1-3 elements
.Lscalar_start:
    cmp %rax, %rcx
    jle .Lend
    
.Lscalar_loop:
    # Load one double
    movsd (%rsi, %rax), %xmm2
    
    # Multiply by scalar (xmm0 still contains a)
    mulsd %xmm0, %xmm2
    
    # Store result back
    movsd %xmm2, (%rsi, %rax)
    
    # Advance by 8 bytes (1 double)
    add $8, %rax
    
    # Continue loop if more elements exist
    cmp %rax, %rcx
    jg .Lscalar_loop
    
.Lend:
    ret

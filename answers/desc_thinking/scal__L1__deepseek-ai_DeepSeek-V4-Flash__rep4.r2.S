.globl scal
.text
scal:
    # System V ABI: rdi = n, xmm0 = a, rsi = x
    
    # Save a in xmm3 (use xmm3 for scalar loop, xmm1 for vector)
    vmovapd %xmm0, %xmm3
    
    # Broadcast a to ymm1 for vectorized multiply
    vbroadcastsd %xmm3, %ymm1
    
    # Use rcx as loop counter
    xor %ecx, %ecx
    
    # Check if n >= 4
    cmp $4, %rdi
    jl  .Lscalar_loop
    
.Lvector_loop:
    # Process 4 doubles at a time
    # Check if at least 4 elements remain: n - i >= 4
    mov %rdi, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl  .Lscalar_loop
    
    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm0
    # Multiply by a (ymm1)
    vmulpd %ymm1, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%rsi,%rcx,8)
    
    # i += 4
    add $4, %rcx
    jmp .Lvector_loop
    
.Lscalar_loop:
    # Handle remaining elements (0 to 3 or entire array if n < 4)
    cmp %rcx, %rdi
    jle .Ldone
    
.Lscalar_loop_inner:
    # Process one element
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm3, %xmm2
    movsd %xmm2, (%rsi,%rcx,8)
    
    inc %rcx
    cmp %rcx, %rdi
    jg .Lscalar_loop_inner
    
.Ldone:
    vzeroupper
    ret

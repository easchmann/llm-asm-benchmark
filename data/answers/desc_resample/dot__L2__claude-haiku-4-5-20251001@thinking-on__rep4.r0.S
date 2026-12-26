.text
.globl dot

dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x pointer (array x)
    # rdx = y pointer (array y)
    # Return: xmm0 (double precision result)
    
    # Initialize accumulator ymm0 to zero
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of 4-element blocks (n / 4)
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n / 4
    
    # Main loop for processing 4 elements at a time
    xor %rax, %rax            # i = 0
    
loop_main:
    cmp %rcx, %rax
    jge skip_main_loop
    
    # Load 4 doubles from x and y arrays
    vmovupd (%rsi,%rax,8), %ymm1   # ymm1 = [x[i+3], x[i+2], x[i+1], x[i]]
    vmovupd (%rdx,%rax,8), %ymm2   # ymm2 = [y[i+3], y[i+2], y[i+1], y[i]]
    
    # Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm1     # ymm1 = x * y (element-wise)
    vaddpd %ymm1, %ymm0, %ymm0     # ymm0 += ymm1
    
    add $4, %rax               # i += 4
    jmp loop_main
    
skip_main_loop:
    # Handle remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx              # rcx = n % 4
    
loop_remainder:
    test %rcx, %rcx
    jz horizontal_sum
    
    movsd (%rsi,%rax,8), %xmm1    # Load single double from x
    movsd (%rdx,%rax,8), %xmm2    # Load single double from y
    
    mulsd %xmm2, %xmm1            # Multiply
    addsd %xmm1, %xmm0            # Add to accumulator
    
    add $1, %rax
    sub $1, %rcx
    jmp loop_remainder
    
horizontal_sum:
    # Sum the 4 partial sums in ymm0 into xmm0
    # After vhaddpd on ymm0 = [d3, d2, d1, d0]:
    # Result = [d2+d3, d2+d3, d0+d1, d0+d1]
    vhaddpd %ymm0, %ymm0, %ymm0
    
    # Extract upper 128 bits and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0            # xmm0[0] = (d0+d1) + (d2+d3) = final sum
    
    vzeroupper                     # Clear upper 128 bits of YMM registers
    ret

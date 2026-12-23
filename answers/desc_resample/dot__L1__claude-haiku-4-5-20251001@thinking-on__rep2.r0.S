.globl dot
dot:
    xorpd %xmm0, %xmm0      # Initialize result accumulator to 0
    xor %r8, %r8            # Initialize scalar index to 0
    
    # Check if n >= 4 to use vector approach
    cmp $3, %rdi
    jle .L_scalar_loop
    
    # Vector processing loop for 4 doubles at a time
    vxorpd %ymm2, %ymm2, %ymm2  # Initialize vector accumulator to 0
    xor %r9, %r9                # Initialize vector iteration counter
    mov %rdi, %r10              # r10 = n
    shr $2, %r10                # r10 = n / 4 (number of complete 4-element blocks)
    
.L_vec_loop:
    cmp %r9, %r10
    jle .L_vec_reduce
    
    # Load 4 doubles from x and y, multiply and accumulate
    vmovupd (%rsi, %r9, 32), %ymm3  # Load 4 doubles from x
    vmovupd (%rdx, %r9, 32), %ymm4  # Load 4 doubles from y
    vmulpd %ymm4, %ymm3, %ymm3      # Multiply
    vaddpd %ymm3, %ymm2, %ymm2      # Accumulate
    
    inc %r9
    jmp .L_vec_loop
    
.L_vec_reduce:
    # Reduce vector accumulator [a, b, c, d] to scalar a+b+c+d
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [c, d]
    addpd %xmm3, %xmm2              # xmm2 = [a+c, b+d]
    
    # Sum the two doubles by shuffling and adding
    movapd %xmm2, %xmm0
    shufpd $1, %xmm0, %xmm1         # xmm1 = [b+d, a+c]
    addsd %xmm1, %xmm0              # xmm0[0] = a+b+c+d
    
    # Set up for scalar remainder loop
    mov %r9, %r8
    shl $2, %r8                      # r8 = r9 * 4 (number of elements processed)
    
.L_scalar_loop:
    cmp %r8, %rdi
    jge .L_done
    
    # Process one remaining element
    movsd (%rsi, %r8, 8), %xmm1
    movsd (%rdx, %r8, 8), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .L_scalar_loop
    
.L_done:
    ret

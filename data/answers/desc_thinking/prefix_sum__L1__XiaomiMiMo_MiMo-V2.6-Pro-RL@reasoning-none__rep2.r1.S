    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # PROLOGUE
    # We don't use callee-saved registers that are not
    # preserved? We don't use them.
    # We can use all volatile registers.
    
    # rdi = n
    # rsi = a
    # rdx = out
    
    # Extract running sum from xmm0/xmm1?
    # The prompt implies we might need to maintain state?
    # Usually prefix_sum is out-of-place and starts from 0.
    # "s <- 0" in the description.
    # So we ignore xmm0/xmm1 contents and assume S=0.
    
    # Optimization: if n < 4, scalar.
    shl $2, %rdi
    cmp $16, %rdi
    jb .prefix_sum_scalar
    shr $2, %rdi # Restore n? No, we need n/4 and n%4.
    
    # Wait, let's keep indices.
    
    mov %rdi, %rax       # n
    mov %rdi, %rcx       # loop count = n / 4
    shr $2, %rcx
    and $3, %rdi         # remainder
    
    # Initialize S = 0
    vpxor %ymm1, %ymm1, %ymm1   # ymm1 = [0, 0, 0, 0]
    
    # 256-bit Mask for blending: Zero lower half, Keep upper half.
    # We can generate this once.
    vpxor %ymm5, %ymm5, %ymm5   # ymm5 = 0
    vpcmpeqq %ymm5, %ymm0, %ymm0 # Create all 1s in ymm0? 
    # No, ymm0 might be used for input args? No, args are GP only.
    # But we want a mask.
    
    # Simpler: Use `vblendd`. It uses an immediate, no register needed.
    # But we need a vector of Zeros to blend with.
    # vpxor %ymm0, %ymm0, %ymm0

    vpxor %ymm0, %ymm0, %ymm0   # Zero vector

    # Main loop (4 elements per iteration)
.prefix_sum_vloop:
    vmovdqu (%rsi), %ymm3           # Load x0..x3
    
    # 1. Intra-lane sum
    # Shift so that x0 -> x1, x2 -> x3
    vpsllq $64, %ymm3, %ymm4        # ymm4 = [0, x0, 0, x2]
    vpaddq %ymm4, %ymm3, %ymm3      # ymm3 = [x0, x0+x1, x2, x2+x3]
    
    # 2. Inter-lane sum
    # s1 = ymm3[1] = x0+x1
    # We want to add s1 to ymm3[2] and ymm3[3].
    
    vpermq $0x55, %ymm3, %ymm4      # Peak at index 1 -> [s1, s1, s1, s1]
    vpblendd $0xF0, %ymm4, %ymm0, %ymm4 # Zero lower half -> [0, 0, s1, s1]
    
    vpaddq %ymm4, %ymm3, %ymm3      # Apply sum -> [x0, x0+x1, x2+s1, x2+x3+s1]
    
    # 3. Add Running Sum (S)
    vpaddq %ymm1, %ymm3, %ymm3      # Add S to all elements
    
    # 4. Store
    vmovdqu %ymm3, (%rdx)
    
    # 5. Update S
    # S is now the last element of ymm3
    vpermq $0xFF, %ymm3, %ymm1      # Broadcast last element -> S
    
    # 6. Advance Pointers
    add $32, %rsi
    add $32, %rdx
    
    dec %rcx
    jnz .prefix_sum_vloop

    # Handle remainder (rdi contains n % 4)
.prefix_sum_scalar:
    # If remainder is 0, we are done
    test %rdi, %rdi
    jz .prefix_sum_done
    
    # Extract S back to scalar register
    vmovq %ymm1, %rax   # Wait, vmovq works on xmm/m64.
    vmovq %xmm1, %rax
    
.prefix_sum_sloop:
    mov (%rsi), %r10    # Load a[i]
    add %r10, %rax      # s += a[i]
    mov %rax, (%rdx)    # out[i] = s
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .prefix_sum_sloop

.prefix_sum_done:
    vzeroupper
    ret

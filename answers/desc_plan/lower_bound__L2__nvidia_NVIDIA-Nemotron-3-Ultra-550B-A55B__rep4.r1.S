.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
    
    # Compute chunks = q / 4, remainder = q % 4
    mov %rdx, %rax          # RAX = q
    mov $4, %r11            # divisor = 4
    xor %rdx, %rdx          # clear RDX for div
    div %r11                # RAX = q/4, RDX = q%4
    mov %rax, %r9           # R9 = chunk count
    mov %rdx, %r10          # R10 = remainder count
    
    # If no chunks, skip to scalar setup
    test %r9, %r9
    jz .L_scalar_setup
    
    # Constants
    vpcmpeqq %ymm6, %ymm6, %ymm6    # YMM6 = all-ones (0xFFFFFFFFFFFFFFFF per lane)
    mov $1, %r11
    vpbroadcastq %r11, %ymm7        # YMM7 = 1 in all lanes
    
    # Initialize bounds: low=0 (YMM1), high=n (YMM2)
    vpbroadcastq %rdi, %ymm2        # YMM2 = n (high)
    vpxor %ymm1, %ymm1, %ymm1       # YMM1 = 0 (low)
    
.L_chunk_loop:
    # Load 4 keys
    vmovdqu (%rcx), %ymm0
    
.L_vsearch_loop:
    # mid = (low + high) >> 1
    vpaddq %ymm2, %ymm1, %ymm3       # YMM3 = low + high
    vpsrlq $1, %ymm3, %ymm3         # YMM3 = mid
    
    # Prepare mask for gather (all lanes active)
    vmovdqa %ymm6, %ymm4            # YMM4 = all-ones (mask)
    # Gather sorted[mid]
    vpgatherqq (%rsi,%ymm3,8), %ymm4, %ymm4
    
    # mask_gt = (keys > gathered)
    vpcmpgtq %ymm0, %ymm4, %ymm5    # YMM5 = mask_gt (keys > gathered)
    
    # mask_ge = ~mask_gt
    vpxor %ymm6, %ymm5, %ymm8       # YMM8 = mask_ge
    
    # mid_plus_1 = mid + 1
    vpaddq %ymm7, %ymm3, %ymm9       # YMM9 = mid + 1
    
    # Update high = (high & mask_gt) | (mid & mask_ge)
    vpand %ymm5, %ymm2, %ymm2       # YMM2 = high & mask_gt
    vpand %ymm8, %ymm3, %ymm3       # YMM3 = mid & mask_ge
    vpor %ymm3, %ymm2, %ymm2        # YMM2 = new high
    
    # Update low = (low & mask_ge) | (mid+1 & mask_gt)
    vpand %ymm8, %ymm1, %ymm1       # YMM1 = low & mask_ge
    vpand %ymm5, %ymm9, %ymm9       # YMM9 = (mid+1) & mask_gt
    vpor %ymm9, %ymm1, %ymm1        # YMM1 = new low
    
    # Check if any lane has high > low
    vpcmpgtq %ymm2, %ymm1, %ymm5    # YMM5 = (high > low)
    vmovmskpd %ymm5, %eax
    test %eax, %eax
    jnz .L_vsearch_loop
    
    # Store 4 results (low bounds)
    vmovdqu %ymm1, (%r8)
    
    # Advance pointers
    add $32, %rcx
    add $32, %r8
    
    dec %r9
    jnz .L_chunk_loop
    
.L_scalar_setup:
    # Save n in R11, move remainder counter to R9
    mov %rdi, %r11          # R11 = n
    mov %r10, %r9           # R9 = remainder counter
    
.L_scalar_loop:
    test %r9, %r9
    jz .L_done
    
.L_scalar_iter:
    mov (%rcx), %r10        # R10 = key
    xor %rax, %rax          # low = 0
    mov %r11, %rdx          # high = n
    push %r9                # save remainder counter
    
.L_scalar_search:
    cmp %rax, %rdx
    je .L_scalar_store
    mov %rax, %rdi
    add %rdx, %rdi
    shr %rdi                # RDI = mid
    mov (%rsi,%rdi,8), %r9  # R9 = sorted[mid]
    cmp %r9, %r10
    lea 1(%rdi), %r9        # R9 = mid + 1
    cmovg %r9, %rax         # low = mid + 1 if key > val
    cmovle %rdi, %rdx       # high = mid if key <= val
    jmp .L_scalar_search
    
.L_scalar_store:
    mov %rax, (%r8)
    add $8, %rcx
    add $8, %r8
    pop %r9                 # restore remainder counter
    dec %r9
    jnz .L_scalar_iter
    
.L_done:
    vzeroupper
    ret

.size lower_bound, .-lower_bound

.text
.globl spmv
.type spmv, @function

# Function arguments:
# %rdi = nrows
# %rsi = ncols
# %rdx = rowptr
# %rcx = col
# %r8  = val
# %r9  = x
# 8(%rsp) = y

spmv:
    # Load y pointer into a register
    movq 8(%rsp), %r11   # r11 = &y[0]
    
    # Prepare for the outer loop
    movq $0, %r10        # r10 = i (row index)

.Louter:
    cmpq %rdi, %r10      # if i >= nrows, finish the loop
    jge .Lend

    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %r10, 8), %rax     # rax = start
    movq 8(%rdx, %r10, 8), %r12    # r12 = end

    # Initialize the sum for the current row
    xorps %xmm0, %xmm0             # clear accumulator

    # Compare start and end to see if the row is empty or too small
    movq %r12, %r13
    subq %rax, %r13                # r13 = len = end - start
    cmpq $4, %r13
    jge .Lvec_loop                 # if len >= 4, use AVX2

    # If len < 4, use scalar for the whole row
    testq %r13, %r13
    jle .Lrow_done

.Lscalar_loop:
    movq (%rcx, %rax, 8), %rbx     # Load col[k]
    movsd (%r8, %rax, 8), %xmm1    # Load val[k]
    mulsd (%r9, %rbx, 8), %xmm1    # val[k] * x[col[k]]
    addsd %xmm1, %xmm0             # Add to sum
    incq %rax
    cmpq %r12, %rax
    jl .Lscalar_loop
    
    jmp .Lrow_done

.Lvec_loop:
    # Calculate length available for vector loop (must be multiple of 4)
    movq %r12, %r13
    subq %rax, %r13
    shrq $2, %r13                  # r13 = (end - start) / 4
    je .Lremainder_start           # if fewer than 4 elements (already handled above, but safety)
    
    # Clear accumulator ymm3
    vxorpd %ymm3, %ymm3, %ymm3
    movq %r13, %r15                # r15 = loop counter

.Lvec_kernel:
    # Load 4 val[k] into ymm0
    vmovupd (%r8, %rax, 8), %xmm0   # Load 2 values
    vmovupd 16(%r8, %rax, 8), %xmm2 # Load 2 more values
    vinsertf128 $1, %xmm2, %ymm0, %ymm0 # Combine into ymm0
    
    # Gather 4 x[col[k]] values
    movq (%rcx, %rax, 8), %rbx
    movq 8(%rcx, %rax, 8), %r13
    movsd (%r9, %rbx, 8), %xmm1
    movsd (%r9, %r13, 8), %xmm4
    
    movq 16(%rcx, %rax, 8), %rbx
    movq 24(%rcx, %rax, 8), %r13
    movsd (%r9, %rbx, 8), %xmm5
    movsd (%r9, %r13, 8), %xmm6
    
    # Combine x values into ymm1
    vunpcklpd %xmm4, %xmm1, %xmm1  # [x0, x1]
    vunpcklpd %xmm6, %xmm5, %xmm5  # [x2, x3]
    vinsertf128 $1, %xmm5, %ymm1, %ymm1 
    
    # Multiply and accumulate
    vmulpd %ymm1, %ymm0, %ymm0     # multiply
    vaddpd %ymm0, %ymm3, %ymm3     # accumulate
    
    addq $4, %rax
    decq %r15
    jnz .Lvec_kernel

    # Horizontal add ymm3
    vextractf128 $1, %ymm3, %xmm1  # Extract high 128 bits to xmm1
    vaddpd %xmm3, %xmm1, %xmm0     # Add lower 128 bits to high 128 bits (128-bit op)
    # xmm0 now contains partial sums
    
    vunpckhpd %xmm0, %xmm0, %xmm1  # Extract high double of xmm0 to xmm1
    vaddsd %xmm1, %xmm0, %xmm0     # Add to get total sum

    vzeroupper # Clear upper ymm registers

.Lremainder_start:
    # Process remaining elements
    cmpq %rax, %r12
    jle .Lrow_done

.Lremainder_loop:
    movq (%rcx, %rax, 8), %rbx     # Load col[k]
    movsd (%r8, %rax, 8), %xmm1    # Load val[k]
    mulsd (%r9, %rbx, 8), %xmm1    # val[k] * x[col[k]]
    addsd %xmm1, %xmm0             # Add to sum
    incq %rax
    cmpq %r12, %rax
    jl .Lremainder_loop            
    
.Lrow_done:
    movsd %xmm0, (%r11, %r10, 8)   # Store result
    incq %r10                      # next row
    jmp .Louter

.Lend:
    xorl %eax, %eax
    ret
.size spmv, .-spmv

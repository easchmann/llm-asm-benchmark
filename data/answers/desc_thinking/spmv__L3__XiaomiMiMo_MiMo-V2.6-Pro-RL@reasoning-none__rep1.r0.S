.text
.globl spmv
.type spmv, @function

# Function arguments:
# %rdi = nrows
# %rsi = ncols (unused)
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
    jge .Lvec_loop                 # if len >= 4, attempt SIMD

    # If len < 4, use scalar for the whole row
    # Check if len is 0 (empty row)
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
    # Compute how many scalar iterations to perform before vectorizing
    # to align val pointer to a 16-byte boundary.
    # k = 4 - (address & 15) / 8.
    # Note: (address & 15) yields 0 or 8. 1 means 1 scalar iter, 0 means 0.
    movq %r8, %r13
    addq %rax, %r13
    addq %rax, %r13                # r13 = addr & 15 (we only care about bit 3)
    andq $8, %r13
    je .Lvec_start                 # if 0, start address is 16-aligned!
    
    # Perform 1 scalar iteration to fix alignment
    movq (%rcx, %rax, 8), %rbx
    movsd (%r8, %rax, 8), %xmm1
    mulsd (%r9, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax

.Lvec_start:
    # Calculate length available for vector loop (must be multiple of 4)
    movq %r12, %r13
    subq %rax, %r13
    shrq $2, %r13
    je .Lremainder_start           # if fewer than 4 elements remain
    
    # Virtual broadcast y vector (0), multiply x vector
    vxorpd %ymm3, %ymm3, %ymm3     # ymm3 = accum vector (0.0)
    movq %r13, %r15

.Lvec_kernel:
    movupd (%r8, %rax, 8), %xmm0   # Load 2 values
    movupd 16(%r8, %rax, 8), %xmm2 # Load 2 more values
    vinsertf128 $1, %xmm2, %ymm0, %ymm0 # Combine into ymm0 (4 values)
    
    movq (%rcx, %rax, 8), %rbx
    movq 8(%rcx, %rax, 8), %r13
    movsd (%r9, %rbx, 8), %xmm1
    movsd (%r9, %r13, 8), %xmm4
    movq 16(%rcx, %rax, 8), %rbx
    movq 24(%rcx, %rax, 8), %r13
    movsd (%r9, %rbx, 8), %xmm5
    movsd (%r9, %r13, 8), %xmm6
    
    vunpcklpd %xmm4, %xmm1, %xmm1  # [x0, x1]
    vunpcklpd %xmm6, %xmm5, %xmm5  # [x2, x3]
    vinsertf128 $1, %xmm5, %ymm1, %ymm1 # Combine x's
    
    vmulpd %ymm1, %ymm0, %ymm0     # multiply
    vaddpd %ymm0, %ymm3, %ymm3     # accumulate
    
    addq $4, %rax
    decq %r15
    jnz .Lvec_kernel

    # Horizontal add ymm3
    vextractf128 $1, %ymm3, %xmm1
    vaddpd %ymm3, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vzeroupper # Clear upper ymm registers (required before calling other functions, good practice)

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
    jl .Lremainder_loop            # Use jl because r12 is max limit, i.e. signed comparison works. jne also works since rax is strictly increasing. 
    
.Lrow_done:
    movsd %xmm0, (%r11, %r10, 8)   # Store result
    incq %r10                      # next row
    jmp .Louter

.Lend:
    xorl %eax, %eax
    ret
.size spmv, .-spmv

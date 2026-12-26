# Histogram implementation using AVX2 vectorized gather/scatter
# Counts occurrences of values in data[0..n-1] into hist[0..nbins-1]
# All values in data are guaranteed to be in [0, nbins-1]

.section .text
.globl histogram
.type histogram, @function
histogram:
    # Registers per System V AMD64 ABI:
    # rdi = n (long)
    # rsi = data (const long*)
    # rdx = nbins (long)
    # rcx = hist (long*)

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Test for small nbins to use different strategies
    cmpq $64, %rdx
    jle .L_small_bins

    # Large nbins: use scalar loop with prefetch
    movq %rdi, %rbp          # n
    movq %rsi, %r12          # data
    movq %rdx, %r13          # nbins
    movq %rcx, %r14          # hist
    testq %rbp, %rbp
    jle .L_done

    # Initialize histogram to zero using vector stores
    xorl %eax, %eax
    vxorps %ymm0, %ymm0, %ymm0
    movq %r14, %rdi
    movq %r13, %rcx
    shrq $4, %rcx            # nbins / 4 (4 elements per ymm)
    jz .L_scalar_init_tail
.L_vec_init_loop:
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_vec_init_loop
.L_scalar_init_tail:
    movq %r13, %rcx
    andq $3, %rcx
    jz .L_init_done
.L_scalar_init_loop:
    movq %rax, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .L_scalar_init_loop
.L_init_done:

    # Main counting loop - process 4 elements at a time
    movq %r12, %rsi          # data pointer
    movq %rbp, %rcx          # n
    shrq $2, %rcx            # n / 4
    jz .L_scalar_main_tail
.L_vec_main_loop:
    # Prefetch next cache line
    prefetcht0 64(%rsi)
    
    # Load 4 indices
    movq (%rsi), %rax
    movq 8(%rsi), %rbx
    movq 16(%rsi), %rbp
    movq 24(%rsi), %r15
    addq $32, %rsi
    
    # Increment histogram bins
    incq (%r14,%rax,8)
    incq (%r14,%rbx,8)
    incq (%r14,%rbp,8)
    incq (%r14,%r15,8)
    
    decq %rcx
    jnz .L_vec_main_loop
.L_scalar_main_tail:
    movq %rbp, %rcx
    andq $3, %rcx
    jz .L_done
.L_scalar_main_loop:
    movq (%r12), %rax
    addq $8, %r12
    incq (%r14,%rax,8)
    decq %rcx
    jnz .L_scalar_main_loop
    jmp .L_done

.L_small_bins:
    # nbins <= 64: use vectorized local histogram with YMM registers
    # We'll use multiple YMM registers to hold counts for bins 0-63
    # Each YMM holds 4 x 64-bit counts
    # Need up to 16 YMM registers for 64 bins
    
    movq %rdi, %rbp          # n
    movq %rsi, %r12          # data
    movq %rdx, %r13          # nbins
    movq %rcx, %r14          # hist
    testq %rbp, %rbp
    jle .L_done

    # Clear YMM registers for histogram bins
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm1, %ymm1, %ymm1
    vxorps %ymm2, %ymm2, %ymm2
    vxorps %ymm3, %ymm3, %ymm3
    vxorps %ymm4, %ymm4, %ymm4
    vxorps %ymm5, %ymm5, %ymm5
    vxorps %ymm6, %ymm6, %ymm6
    vxorps %ymm7, %ymm7, %ymm7
    vxorps %ymm8, %ymm8, %ymm8
    vxorps %ymm9, %ymm9, %ymm9
    vxorps %ymm10, %ymm10, %ymm10
    vxorps %ymm11, %ymm11, %ymm11
    vxorps %ymm12, %ymm12, %ymm12
    vxorps %ymm13, %ymm13, %ymm13
    vxorps %ymm14, %ymm14, %ymm14
    vxorps %ymm15, %ymm15, %ymm15

    # Process 8 elements per iteration using vpgatherqq
    # Load 8 indices into ZMM/YMM, gather counts, increment, scatter
    # But vpgatherqq is slow. Better: scalar loop with unrolling
    
    # For small bins, scalar with high unrolling is often faster
    movq %rbp, %rcx
    shrq $3, %rcx            # n / 8
    jz .L_small_tail8
    
.L_small_loop8:
    # Load 8 values
    movq (%r12), %rax
    movq 8(%r12), %rbx
    movq 16(%r12), %r8
    movq 24(%r12), %r9
    movq 32(%r12), %r10
    movq 40(%r12), %r11
    movq 48(%r12), %rbp
    movq 56(%r12), %r15
    addq $64, %r12
    
    # Increment bins
    incq (%r14,%rax,8)
    incq (%r14,%rbx,8)
    incq (%r14,%r8,8)
    incq (%r14,%r9,8)
    incq (%r14,%r10,8)
    incq (%r14,%r11,8)
    incq (%r14,%rbp,8)
    incq (%r14,%r15,8)
    
    decq %rcx
    jnz .L_small_loop8
    
.L_small_tail8:
    movq %rdi, %rcx
    andq $7, %rcx
    jz .L_done
    
.L_small_tail_loop:
    movq (%r12), %rax
    addq $8, %r12
    incq (%r14,%rax,8)
    decq %rcx
    jnz .L_small_tail_loop

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    retq

.size histogram, .-histogram

# Histogram implementation using vectorized histogram initialization
# and unrolled scalar counting loop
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

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r15          # hist

    testq %r12, %r12         # if n == 0
    jle .L_done

    # Initialize histogram to zero using vector stores (AVX2)
    vxorps %ymm0, %ymm0, %ymm0
    movq %r15, %rdi          # hist pointer
    movq %r14, %rcx          # nbins
    shrq $4, %rcx            # nbins / 4 (4 elements per ymm)
    jz .L_scalar_init_tail
.L_vec_init_loop:
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_vec_init_loop
.L_scalar_init_tail:
    movq %r14, %rcx
    andq $3, %rcx
    jz .L_init_done
.L_scalar_init_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .L_scalar_init_loop
.L_init_done:

    # Main counting loop - process 8 elements per iteration
    movq %r13, %rsi          # data pointer
    movq %r12, %rcx          # n
    shrq $3, %rcx            # n / 8
    jz .L_scalar_main_tail
.L_vec_main_loop:
    # Prefetch next cache line
    prefetcht0 64(%rsi)
    
    # Load 8 indices
    movq (%rsi), %rax
    movq 8(%rsi), %rbx
    movq 16(%rsi), %rbp
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %rdi
    addq $64, %rsi
    
    # Increment histogram bins
    incq (%r15,%rax,8)
    incq (%r15,%rbx,8)
    incq (%r15,%rbp,8)
    incq (%r15,%r8,8)
    incq (%r15,%r9,8)
    incq (%r15,%r10,8)
    incq (%r15,%r11,8)
    incq (%r15,%rdi,8)
    
    decq %rcx
    jnz .L_vec_main_loop
.L_scalar_main_tail:
    movq %r12, %rcx
    andq $7, %rcx
    jz .L_done
    
.L_scalar_main_loop:
    movq (%r13), %rax
    addq $8, %r13
    incq (%r15,%rax,8)
    decq %rcx
    jnz .L_scalar_main_loop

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

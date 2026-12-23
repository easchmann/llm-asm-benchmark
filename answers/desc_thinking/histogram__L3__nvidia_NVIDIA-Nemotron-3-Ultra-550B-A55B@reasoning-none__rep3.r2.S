# Histogram implementation using scalar loop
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

    # Main counting loop - scalar with unrolling
    movq %r13, %rsi          # data pointer
    movq %r12, %rcx          # n
    andq $-8, %rcx           # Round down to multiple of 8
    jz .L_scalar_main_tail
    
.L_vec_main_loop:
    # Process 8 elements per iteration
    movq (%rsi), %rax
    incq (%r15,%rax,8)
    movq 8(%rsi), %rax
    incq (%r15,%rax,8)
    movq 16(%rsi), %rax
    incq (%r15,%rax,8)
    movq 24(%rsi), %rax
    incq (%r15,%rax,8)
    movq 32(%rsi), %rax
    incq (%r15,%rax,8)
    movq 40(%rsi), %rax
    incq (%r15,%rax,8)
    movq 48(%rsi), %rax
    incq (%r15,%rax,8)
    movq 56(%rsi), %rax
    incq (%r15,%rax,8)
    
    addq $64, %rsi
    subq $8, %rcx
    jnz .L_vec_main_loop
    
.L_scalar_main_tail:
    # Process remaining elements (0-7)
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

.globl histogram
.text
histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    testq %rdx, %rdx
    jle .Lreturn

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r12        # r12 = nbins
    movq %rcx, %r13        # r13 = hist
    movq %rsi, %r14        # r14 = data
    movq %rdi, %r15        # r15 = n

    # Initialize hist to zero using 256-bit stores
    xorl %eax, %eax
    vpxor %ymm0, %ymm0, %ymm0
    movq %r13, %rdi
    movq %r12, %rcx

.Linit_loop:
    cmpq $4, %rcx
    jl .Linit_scalar
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Linit_loop

.Linit_scalar:
    testq %rcx, %rcx
    je .Linit_done
    movq %rax, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Linit_scalar

.Linit_done:
    # Vectorized histogram computation
    # Process data in chunks of 8 elements
    movq %r14, %rsi        # rsi = data
    movq %r15, %rcx        # rcx = n
    movq %r13, %rdi        # rdi = hist (base)
    movq %r12, %rbp        # rbp = nbins

    # Check if nbins is small enough for AVX2 gather (max 256 bins for 8-bit indices)
    # We'll use scalar for simplicity and correctness with arbitrary nbins
    # But we can still vectorize the loading of data
    
    testq %rcx, %rcx
    je .Lcompute_done

.Lcompute_loop:
    # Process 8 elements at a time
    cmpq $8, %rcx
    jl .Lcompute_scalar

    # Load 8 data values (64-bit each) - 64 bytes total
    # We'll load them in two 256-bit loads
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1
    
    # Extract the 8 indices and increment histogram
    # We have to do this scalarly since indices are 64-bit and scattered
    vmovq %xmm0, %rax      # data[0]
    vpextrq $1, %xmm0, %rbx # data[1]
    vpextrq $2, %xmm0, %r8  # data[2]
    vpextrq $3, %xmm0, %r9  # data[3]
    vmovq %xmm1, %r10       # data[4]
    vpextrq $1, %xmm1, %r11 # data[5]
    vpextrq $2, %xmm1, %r12 # data[6]
    vpextrq $3, %xmm1, %r13 # data[7]

    # Increment histogram bins
    incq (%rdi, %rax, 8)
    incq (%rdi, %rbx, 8)
    incq (%rdi, %r8, 8)
    incq (%rdi, %r9, 8)
    incq (%rdi, %r10, 8)
    incq (%rdi, %r11, 8)
    incq (%rdi, %r12, 8)
    incq (%rdi, %r13, 8)

    addq $64, %rsi         # advance data by 8 elements (64 bytes)
    subq $8, %rcx
    jmp .Lcompute_loop

.Lcompute_scalar:
    # Process remaining elements (0-7)
    testq %rcx, %rcx
    je .Lcompute_done
    
    movq (%rsi), %rax
    incq (%rdi, %rax, 8)
    addq $8, %rsi
    decq %rcx
    jmp .Lcompute_scalar

.Lcompute_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

.Lreturn:
    ret

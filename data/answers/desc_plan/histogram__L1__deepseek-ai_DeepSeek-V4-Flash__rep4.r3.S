    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r13        # r13 = n
    movq %rsi, %r14        # r14 = data
    movq %rdx, %r12        # r12 = nbins
    movq %rcx, %r15        # r15 = hist

    # === Zeroing loop ===
    movq %r12, %rax        # rax = nbins
    shrq $2, %rax          # rax = nbins / 4 (number of full 256-bit vectors)
    xorl %r10d, %r10d      # r10 = loop counter

    vpxor %ymm0, %ymm0, %ymm0   # zero vector

    testq %rax, %rax
    jz .Lzero_tail         # if no full vectors, go to tail

.Lzero_loop:
    # Compute address: hist + r10*32 (r10*4*8 = r10*32)
    movq %r10, %rbx
    shlq $5, %rbx          # rbx = r10 * 32
    vmovdqu %ymm0, (%r15,%rbx)  # store zero vector
    incq %r10
    cmpq %rax, %r10
    jne .Lzero_loop

.Lzero_tail:
    # Zero remaining (nbins % 4) elements
    movq %rax, %rbx        # rbx = nbins_full
    shlq $5, %rbx          # rbx = nbins_full * 32
    addq %r15, %rbx        # rbx = hist + nbins_full*32
    movq %r12, %rax        # rax = nbins
    andq $3, %rax          # rax = nbins % 4
    xorl %r11d, %r11d      # r11 = tail counter

    testq %rax, %rax
    jz .Lzero_done

.Lzero_tail_loop:
    movq $0, (%rbx,%r11,8) # store 0
    incq %r11
    cmpq %rax, %r11
    jne .Lzero_tail_loop

.Lzero_done:

    # === Histogram loop ===
    movq %r13, %rax        # rax = n
    shrq $3, %rax          # rax = n / 8 (number of full AVX2 iterations)
    xorl %r10d, %r10d      # r10 = loop counter

    testq %rax, %rax
    jz .Lhist_tail        # if no full iterations, go to tail

.Lhist_loop:
    # Load 8 elements from data: data + r10*64 (r10*8*8)
    movq %r10, %rbx
    shlq $6, %rbx          # rbx = r10 * 64
    vmovdqu (%r14,%rbx), %ymm0

    # Process element 0
    vpextrq $0, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 1
    vpextrq $1, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 2
    vpextrq $2, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 3
    vpextrq $3, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 4
    vpextrq $4, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 5
    vpextrq $5, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 6
    vpextrq $6, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 7
    vpextrq $7, %ymm0, %rbx
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    incq %r10
    cmpq %rax, %r10
    jne .Lhist_loop

.Lhist_tail:
    # Handle remaining elements (n % 8)
    movq %r13, %rax        # rax = n
    andq $7, %rax          # rax = n % 8
    # Compute data + n_full*8 (n_full = rax_initial = n/8)
    # r10 currently = n/8 (loop counter after loop)
    movq %r10, %rbx
    shlq $3, %rbx          # rbx = n_full * 8
    addq %r14, %rbx        # rbx = data + n_full*8
    xorl %r11d, %r11d      # r11 = tail counter

    testq %rax, %rax
    jz .Lhist_done

.Lhist_tail_loop:
    movq (%rbx,%r11,8), %rcx      # load data element
    movq (%r15,%rcx,8), %r8       # load hist value
    addq $1, %r8                  # increment
    movq %r8, (%r15,%rcx,8)       # store back
    incq %r11
    cmpq %rax, %r11
    jne .Lhist_tail_loop

.Lhist_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size histogram, .-histogram

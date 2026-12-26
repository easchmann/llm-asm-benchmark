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

    cmpq %r10, %rax
    je .Lzero_tail         # if no full vectors, go to tail

.Lzero_loop:
    vmovdqu %ymm0, (%r15,%r10,32)  # store zero vector
    incq %r10
    cmpq %r10, %rax
    jne .Lzero_loop

.Lzero_tail:
    # Zero remaining (nbins % 4) elements
    leaq (%r15,%r10,32), %rbx     # rbx = hist + nbins_full*32 (offset in bytes)
    movq %r12, %rax               # rax = nbins
    andq $3, %rax                 # rax = nbins % 4
    xorl %r11d, %r11d             # r11 = tail counter

    cmpq %r11, %rax
    je .Lzero_done

.Lzero_tail_loop:
    movq $0, (%rbx,%r11,8)        # store 0
    incq %r11
    cmpq %r11, %rax
    jne .Lzero_tail_loop

.Lzero_done:

    # === Histogram loop ===
    movq %r13, %rax               # rax = n
    shrq $3, %rax                 # rax = n / 8 (number of full AVX2 iterations)
    xorl %r10d, %r10d             # r10 = loop counter

    cmpq %r10, %rax
    je .Lhist_tail                # if no full iterations, go to tail

.Lhist_loop:
    # Load 8 elements from data
    vmovdqu (%r14,%r10,64), %ymm0

    # Process element 0
    vpextrq %rbx, %ymm0, $0
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 1
    vpextrq %rbx, %ymm0, $1
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 2
    vpextrq %rbx, %ymm0, $2
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 3
    vpextrq %rbx, %ymm0, $3
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 4
    vpextrq %rbx, %ymm0, $4
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 5
    vpextrq %rbx, %ymm0, $5
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 6
    vpextrq %rbx, %ymm0, $6
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    # Process element 7
    vpextrq %rbx, %ymm0, $7
    movq (%r15,%rbx,8), %r11
    addq $1, %r11
    movq %r11, (%r15,%rbx,8)

    incq %r10
    cmpq %r10, %rax
    jne .Lhist_loop

.Lhist_tail:
    # Handle remaining elements (n % 8)
    movq %r13, %rax               # rax = n
    andq $7, %rax                 # rax = n % 8
    leaq (%r14,%r10,64), %rbx     # rbx = data + n_full*64 (byte offset)
    xorl %r11d, %r11d             # r11 = tail counter

    cmpq %r11, %rax
    je .Lhist_done

.Lhist_tail_loop:
    movq (%rbx,%r11,8), %rcx      # load data element
    movq (%r15,%rcx,8), %r8       # load hist value
    addq $1, %r8                  # increment
    movq %r8, (%r15,%rcx,8)       # store back
    incq %r11
    cmpq %r11, %rax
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

.text
.global histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements in data)
    #   rsi = data (const long*)
    #   rdx = nbins (number of bins)
    #   rcx = hist (long*)

    # Save callee-saved registers we will clobber
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- 1. Zero-initialize hist[0..nbins-1] ----
    movq    %rdx, %r14          # r14 = nbins
    movq    %rcx, %r15          # r15 = hist
    testq   %r14, %r14
    jle     .Lzero_done         # nbins >= 1 by contract, but be safe

    # Use 128-bit stores (two longs) where possible
    movq    %r14, %rax
    shrq    $1, %rax            # rax = nbins / 2  (number of 128-bit pairs)
    xorpd   %xmm0, %xmm0        # two zeros
    testq   %rax, %rax
    jz      .Lzero_odd
    .p2align 4
.Lzero_pair_loop:
    movdqu  %xmm0, (%r15)
    addq    $16, %r15
    decq    %rax
    jnz     .Lzero_pair_loop
.Lzero_odd:
    testb   $1, %r14b
    jz      .Lzero_done
    movq    $0, (%r15)          # store the last element if nbins is odd
.Lzero_done:

    # ---- 2. Main histogram loop (scalar with unrolling) ----
    movq    %rdi, %rax          # rax = n (loop counter)
    movq    %rsi, %r12          # r12 = data pointer
    movq    %rcx, %r13          # r13 = hist base (keep rcx for later if needed)
    testq   %rax, %rax
    jz      .Ldone              # n >= 1 by contract, but be safe

    # Process 4 elements per iteration
    movq    %rax, %rbp
    shrq    $2, %rbp            # rbp = n / 4
    testq   %rbp, %rbp
    jz      .Lremainder

    .p2align 4
.Lquad_loop:
    # Load 4 indices
    movq    (%r12), %r8
    movq    8(%r12), %r9
    movq    16(%r12), %r10
    movq    24(%r12), %r11
    addq    $32, %r12

    # Increment 4 bins
    incq    (%r13, %r8, 8)
    incq    (%r13, %r9, 8)
    incq    (%r13, %r10, 8)
    incq    (%r13, %r11, 8)

    decq    %rbp
    jnz     .Lquad_loop

.Lremainder:
    # Handle remaining 0..3 elements
    andq    $3, %rax
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    movq    (%r12), %r8
    addq    $8, %r12
    incq    (%r13, %r8, 8)
    decq    %rax
    jnz     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq
.size histogram, .-histogram

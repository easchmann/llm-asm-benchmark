    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 args: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
histogram:
    pushq %rbx

    # Register plan:
    #   %rbx = hist (base pointer for increments)
    #   %rsi = current data pointer
    #   %r11 = one-past-end of data (data + n*8)
    #   %r8  = remaining bytes to zero in hist
    #   %rcx = current zeroing pointer into hist
    #   %rax, %rdx = scratch
    movq %rcx, %rbx               # rbx = hist
    leaq (%rsi,%rdi,8), %r11      # r11 = data + n*8  (one past end)
    movq %rdx, %r8
    shlq $3, %r8                  # r8 = nbins*8 bytes

    # -------- Zero hist[0..nbins) --------
    vpxor %xmm0, %xmm0, %xmm0     # zero vector (also zeroes ymm0)
.Lzero32:
    cmpq $32, %r8
    jb .Lzero16
    vmovdqu %ymm0, (%rcx)
    addq $32, %rcx
    subq $32, %r8
    jmp .Lzero32
.Lzero16:
    cmpq $16, %r8
    jb .Lzero8
    movdqu %xmm0, (%rcx)
    addq $16, %rcx
    subq $16, %r8
.Lzero8:
    testq %r8, %r8
    jz .Lcount
.Lzero_loop8:
    movq $0, (%rcx)
    addq $8, %rcx
    subq $8, %r8
    ja .Lzero_loop8

    # -------- Count occurrences --------
    # hist is output-only and vector-store-heavy at start;
    # the increment loop is scalar because the scatter (indexed
    # store) cannot be vectorized without AVX-512.
    vzeroupper
.Lcount_loop:
    cmpq %r11, %rsi
    jae .Ldone
    prefetcht0 128(%rsi)
    movq (%rsi), %rax             # v = data[i], guaranteed in [0, nbins)
    incq (%rbx,%rax,8)            # hist[v]++
    addq $8, %rsi
    jmp .Lcount_loop
.Ldone:
    popq %rbx
    ret

    .size histogram, .-histogram

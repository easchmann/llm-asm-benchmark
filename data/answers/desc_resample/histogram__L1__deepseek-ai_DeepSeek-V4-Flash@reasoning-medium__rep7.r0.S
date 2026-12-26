    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Zero out hist array
    movq    %rcx, %r9           # r9 = hist pointer
    movq    %rdx, %r8           # r8 = nbins
    xorps   %xmm0, %xmm0        # xmm0 = 0

    # Use 128-bit SSE stores for pairs of longs
    cmpq    $2, %r8
    jb      scalar_zero
    movq    %r8, %r10
    shrq    $1, %r10            # r10 = nbins / 2 (number of pairs)
vector_zero_loop:
    movups  %xmm0, (%r9)        # store 16 zero bytes
    addq    $16, %r9
    decq    %r10
    jnz     vector_zero_loop

    # handle odd last element
    andq    $1, %r8
scalar_zero:
    testq   %r8, %r8
    jz      zero_done
    movq    $0, (%r9)
zero_done:

    # Histogram loop
    cmpq    $4, %rdi
    jl      tail_loop

main_loop:
    # process 4 elements
    movq    (%rsi), %rax
    movq    8(%rsi), %rdx
    movq    16(%rsi), %r8
    movq    24(%rsi), %r9

    leaq    (%rcx,%rax,8), %r10
    incq    (%r10)
    leaq    (%rcx,%rdx,8), %r10
    incq    (%r10)
    leaq    (%rcx,%r8,8), %r10
    incq    (%r10)
    leaq    (%rcx,%r9,8), %r10
    incq    (%r10)

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     main_loop

tail_loop:
    testq   %rdi, %rdi
    jz      done
    movq    (%rsi), %rax
    leaq    (%rcx,%rax,8), %r8
    incq    (%r8)
    addq    $8, %rsi
    decq    %rdi
    jnz     tail_loop

done:
    ret

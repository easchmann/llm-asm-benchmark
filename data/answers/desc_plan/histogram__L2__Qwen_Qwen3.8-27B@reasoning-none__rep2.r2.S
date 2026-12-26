	.globl histogram
	.text
	.p2align 4

histogram:
    # Arguments (System V x86-64):
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save nbins and hist pointer since rep stosq will clobber %rdx and %rcx
    movq %rdx, %r11          # r11 = nbins
    movq %rcx, %r10          # r10 = hist base pointer

    # Zero out hist array using rep stosq
    # hist has nbins elements, each 8 bytes
    xorq %rax, %rax
    movq %r10, %rcx          # destination = hist
    movq %r11, %rdx          # count = nbins
    rep stosq

    # Main loop: iterate over data and increment histogram bins
    # %rsi = data base, %rdi = n, %r10 = hist base
    # We'll use %r8 as index i

    testq %rdi, %rdi
    je .Ldone                 # if n == 0, skip loop (though n >= 1 per spec)

    movq $0, %r8

.Lloop:
    # Load data[i] into %r9
    movq 8(%rsi, %r8, 8), %r9

    # Increment hist[data[i]]
    # hist[bin] is at %r10 + bin*8
    addq $1, 8(%r10, %r9, 8)

    # Next iteration
    incq %r8
    cmpq %r8, %rdi
    jl .Lloop

.Ldone:
    ret

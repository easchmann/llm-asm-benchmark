.globl histogram
.text
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Zero out hist[0..nbins-1]
    xorq %r8, %r8
.zero_loop:
    movq $0, (%rcx, %r8, 8)
    incq %r8
    cmpq %rdx, %r8
    jne .zero_loop

    # Accumulate histogram
    xorq %r8, %r8
.main_loop:
    movq (%rsi, %r8, 8), %r9
    incq (%rcx, %r9, 8)
    incq %r8
    cmpq %rdi, %r8
    jne .main_loop

    ret

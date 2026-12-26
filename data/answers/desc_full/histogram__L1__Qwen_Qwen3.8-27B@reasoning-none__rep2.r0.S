    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V ABI:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r14 = nbins, r15 = n
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %rsi, %r13   # data pointer
    movq    %rcx, %r12   # hist pointer

    # Zero out hist array: nbins * 8 bytes
    # Use memset-like approach with stores
    leaq    0(%r12), %rax
    # r14 = nbins, each element is 8 bytes
    # We'll zero using a loop with as many 64-bit stores as possible

    # Let's compute number of 8-byte words = nbins
    # Since nbins >= 1, we can do this

    # Zero hist using a loop
    # Use a counter
    movq    $0, %rax
    movq    %r14, %rbx      # rbx = nbins (count)

.L_zero_loop:
    movq    $0, 8*(%r12, %rax)
    incq    %rax
    cmpq    %rax, %rbx
    jne     .L_zero_loop

    # Now process data array: for each i in [0, n)
    # hist[data[i]]++

    # We'll loop over data
    # r13 = data pointer
    # r12 = hist pointer
    # r15 = n (count)
    # r14 = nbins (not needed for bounds check since we trust input)

    movq    $0, %rax        # index i
    movq    %r15, %rbx      # rbx = n

.L_main_loop:
    # Load data[i]
    movq    (%r13, %rax, 8), %rcx
    # rcx is the bin index, between 0 and nbins-1
    # Compute hist + rcx*8
    # Since hist is long* and each element is 8 bytes
    # offset = rcx * 8
    # We can do: lea (rcx*8)(r12), %r8 or use shift
    # Let's use: movq (%r12, %rcx, 8), %rd8
    # But %rd8 is 64-bit register, available in x86-64

    movq    8*(%r12, %rcx), %r8
    incq    %r8
    movq    %r8, 8*(%r12, %rcx)

    incq    %rax
    cmpq    %rax, %rbx
    jne     .L_main_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram

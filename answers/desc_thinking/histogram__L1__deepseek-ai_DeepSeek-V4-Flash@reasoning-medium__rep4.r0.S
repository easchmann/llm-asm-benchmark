.text
.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for safe keeping
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = data
    movq    %rdx, %r14        # r14 = nbins
    movq    %rcx, %r15        # r15 = hist

    # Zero out hist (nbins longs)
    movq    %r14, %rcx        # count = nbins
    xorl    %eax, %eax        # value = 0
    cld
    movq    %r15, %rdi        # dest = hist
    rep stosq                 # write nbins zero long words

    # Counting pass
    movq    %r12, %rcx        # rcx = n
    movq    %r13, %rbx        # rbx = current data pointer
    movq    %r15, %rdx        # rdx = hist base

    # Process main loop in chunks of 4
    movq    %rcx, %rax        # rax = n
    shrq    $2, %rax          # rax = n / 4 (number of full blocks)
    andq    $3, %rcx          # rcx = n % 4 (remainder)

    testq   %rax, %rax
    jz      .L_remainder      # if no full blocks, go to remainder

.L_block_loop:
    # Process 4 indices
    movq    (%rbx), %r8
    incq    (%rdx,%r8,8)
    movq    8(%rbx), %r8
    incq    (%rdx,%r8,8)
    movq    16(%rbx), %r8
    incq    (%rdx,%r8,8)
    movq    24(%rbx), %r8
    incq    (%rdx,%r8,8)

    addq    $32, %rbx         # advance by 4 longs
    decq    %rax
    jnz     .L_block_loop

.L_remainder:
    testq   %rcx, %rcx
    jz      .L_done

.L_remainder_loop:
    # Process one index
    movq    (%rbx), %r8
    incq    (%rdx,%r8,8)

    addq    $8, %rbx          # advance by 1 long
    decq    %rcx
    jnz     .L_remainder_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

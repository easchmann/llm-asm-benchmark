.section .text
.globl histogram
.type histogram, @function
histogram:
    # Save callee-saved register rbx (used to hold hist base address)
    pushq   %rbx

    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save arguments in preserved registers
    movq    %rcx, %rbx        # rbx = hist (base address)
    movq    %rdi, %r8         # r8  = n (loop count)

    # Zero out hist[0..nbins-1] using rep stosq
    movq    %rbx, %rdi        # rdi = hist (destination for stosq)
    movq    %rdx, %rcx        # rcx = nbins (count for stosq)
    xorl    %eax, %eax        # rax = 0 (value to store)
    rep stosq                 # zero hist

    # Main histogram loop
    movq    %r8, %rcx         # rcx = n
    xorq    %rax, %rax        # rax = i = 0

    # Unroll loop by 4
    subq    $3, %rcx          # rcx = n - 3
    jbe     .Ltail            # if n <= 3, skip unrolled loop

.Loop4:
    # Iteration 0
    movq    (%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    # Iteration 1
    movq    8(%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    # Iteration 2
    movq    16(%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    # Iteration 3
    movq    24(%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)

    addq    $4, %rax          # i += 4
    cmpq    %rax, %rcx        # compare i with n-3
    ja      .Loop4            # jump if n-3 > i (unsigned)

.Ltail:
    # Handle remaining 0-3 elements
    cmpq    %r8, %rax         # compare i with n
    jae     .Lend             # if i >= n, done

    movq    (%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jae     .Lend

    movq    (%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jae     .Lend

    movq    (%rsi,%rax,8), %rdx
    incq    (%rbx,%rdx,8)
    # incq %rax  # not needed

.Lend:
    popq    %rbx
    ret

.size histogram, .-histogram

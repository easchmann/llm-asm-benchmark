    .section .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r8  = running sum
    # rcx = index i

    xorl    %eax, %eax      # i = 0
    xorl    %r8d, %r8d     # sum = 0

.Loop:
    # Load a[i]: address = rsi + rcx*8
    movq    (%rsi,%rcx,8), %rax
    addq    %rax, %r8       # sum += a[i]
    movq    %r8, (%rdx,%rcx,8)  # out[i] = sum
    incl    %eax            # i++
    cmpl    %edi, %eax
    jl      .Loop

    ret
    .size prefix_sum, .-prefix_sum

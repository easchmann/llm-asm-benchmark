.text
.globl histogram
histogram:
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r13      # n
    movq %rsi, %r14      # data
    movq %rcx, %r12      # hist

    # Zero out hist array of nbins elements
    movq %r12, %rdi      # dest = hist
    movq %rdx, %rcx      # count = nbins
    xorl %eax, %eax      # value = 0
    rep stosq            # *rdi++ = rax, rcx times

    # Build histogram: for i = 0..n-1: hist[data[i]]++
    xorl %ecx, %ecx      # i = 0
.Lloop:
    movq (%r14,%rcx,8), %rax   # load data[i]
    incq (%r12,%rax,8)         # hist[data[i]]++
    incq %rcx                  # i++
    cmpq %r13, %rcx
    jl .Lloop

    popq %r14
    popq %r13
    popq %r12
    ret

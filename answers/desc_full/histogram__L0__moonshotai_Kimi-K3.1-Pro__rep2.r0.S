    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Save n and hist before rep stosq repurposes RDI and RCX.
    movq    %rdi, %r9              # r9 = n
    movq    %rcx, %r8              # r8 = hist base

    # Zero hist[0 .. nbins-1].
    movq    %r8, %rdi
    movq    %rdx, %rcx             # rcx = nbins
    xorl    %eax, %eax
    rep stosq

    # Accumulate the histogram. n is at least 1.
    xorl    %edx, %edx             # rdx = i = 0
    .p2align 4
.Lhistogram_count:
    movq    (%rsi,%rdx,8), %rax    # rax = data[i]
    incq    (%r8,%rax,8)           # hist[data[i]]++
    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lhistogram_count

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits

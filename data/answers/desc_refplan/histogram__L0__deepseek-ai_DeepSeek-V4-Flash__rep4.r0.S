.globl histogram
histogram:
    // Clear hist
    xorl %eax, %eax                // b = 0
    cmpq %rdx, %rax                // while b < nbins
    jge .clear_done
.clear_loop:
    movq $0, (%rcx,%rax,8)         // hist[b] = 0
    incq %rax
    cmpq %rdx, %rax
    jl .clear_loop
.clear_done:

    // Count occurrences
    xorl %eax, %eax                // i = 0
    cmpq %rdi, %rax                // while i < n
    jge .count_done
.count_loop:
    movq (%rsi,%rax,8), %r8        // r8 = data[i]
    incq (%rcx,%r8,8)              // hist[data[i]]++
    incq %rax
    cmpq %rdi, %rax
    jl .count_loop
.count_done:

    ret

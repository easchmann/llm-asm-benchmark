.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    pushq %rbx               # save rbx (callee-saved)

    # Zero out hist array
    testq %rdx, %rdx
    jle .done_zero            # if nbins <= 0, nothing to zero (but nbins >= 1 per spec)

    xorl %eax, %eax           # i = 0
    movq %rdx, %r8            # r8 = nbins

.Lzero_loop:
    movq $0, (%rcx,%rax,8)    # hist[i] = 0
    addq $1, %rax
    cmpq %r8, %rax
    jl .Lzero_loop

.done_zero:
    # Now accumulate histogram
    xorl %eax, %eax           # i = 0
    movq %rdx, %r8            # r8 = nbins (for bounds, though not needed per spec)

.Lloop:
    cmpq %rdi, %rax           # i < n ?
    jge .done

    movq (%rsi,%rax,8), %r9   # data[i]
    leaq (%rcx,%r9,8), %r10   # &hist[data[i]]
    incq (%r10)               # hist[data[i]]++

    addq $1, %rax             # i++
    jmp .Lloop

.done:
    popq %rbx
    ret

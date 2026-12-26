# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Strategy: first zero the hist array (using rep stosq), then iterate
# over data and increment hist[data[i]] for each element.

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save the loop bounds / pointers we need across the zeroing pass.
    # rdi, rax, rcx will be clobbered by rep stosq.
    movq    %rdi, %r9              # r9 = n
    movq    %rcx, %r10             # r10 = hist (output base)

    # ---- Zero hist[0 .. nbins-1] ----
    movq    %rcx, %rdi             # rdi = hist destination
    movq    %rdx, %rcx             # rcx = nbins (element count for stosq)
    xorl    %eax, %eax             # rax = 0 (value to store)
    rep stosq                      # fill hist with nbins zeros

    # ---- Counting pass ----
    movq    %r10, %rcx             # rcx = hist again
    xorl    %r8d, %r8d             # r8 = i (index into data)

.Lcount_loop:
    cmpq    %r9, %r8               # i vs n
    jae     .Ldone                 # i >= n -> finished

    movq    (%rsi,%r8,8), %rax     # rax = data[i] (value in 0..nbins-1)
    incq    %r8                    # i++ (done before memory bump so we
                                   # don't hold a read-modify-write addr
                                   # across an instruction that could be
                                   # reordered around it; also keeps the
                                   # loop counter independent of rax)
    incq    (%rcx,%rax,8)          # hist[data[i]]++
    jmp     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits

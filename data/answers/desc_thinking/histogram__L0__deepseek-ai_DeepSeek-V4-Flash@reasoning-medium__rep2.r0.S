.globl histogram
.type histogram, @function

histogram:
    # Save original registers we need later
    movq %rdi, %r8        # r8 = n
    movq %rcx, %r9        # r9 = hist base

    # Zero the hist array using rep stosq
    movq %rdx, %rcx       # rcx = nbins (count of qwords)
    movq %r9, %rdi        # rdi = hist base
    xorl %eax, %eax       # fill value = 0
    cld                   # clear direction flag
    rep stosq             # zero nbins qwords

    # Restore registers
    movq %r8, %rdi        # rdi = n
    movq %r9, %rcx        # rcx = hist base

    # Counting loop
    movq %rdi, %r8        # r8 = i (loop counter)
    testq %r8, %r8
    jz   .Lcount_done

.Lcount_loop:
    movq (%rsi), %rax     # load data[i]
    incq (%rcx,%rax,8)    # hist[data[i]]++
    addq $8, %rsi         # move to next data element
    decq %r8
    jnz  .Lcount_loop

.Lcount_done:
    ret

.size histogram, .-histogram

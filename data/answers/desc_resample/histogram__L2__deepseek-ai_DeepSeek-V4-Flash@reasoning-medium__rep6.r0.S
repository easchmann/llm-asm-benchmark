    .text
.globl histogram
.type histogram, @function
histogram:
    # Zero out the histogram array
    vpxor %ymm0, %ymm0, %ymm0       # zero vector (4 longs)

    movq %rdx, %rax                 # rax = nbins
    xorl %r8d, %r8d                 # r8 = byte offset into hist

zero_hist_loop:
    cmpq $4, %rax
    jb zero_hist_remainder          # less than 4 longs left

    vmovdqu %ymm0, (%rcx,%r8)       # store 4 zeros at hist + r8
    subq $4, %rax                   # count -= 4
    addq $32, %r8                   # byte offset += 32
    jmp zero_hist_loop

zero_hist_remainder:
    testq %rax, %rax
    jz zero_hist_done

zero_hist_scalar:
    movq $0, (%rcx,%r8)             # store one zero
    addq $8, %r8                    # move to next long
    decq %rax
    jnz zero_hist_scalar

zero_hist_done:
    # Count occurrences in data
    xorl %r8d, %r8d                 # i = 0 (loop index)

count_loop:
    cmpq %r8, %rdi                  # compare n (rdi) with i (r8)
    jbe count_done                  # if n <= i, exit

    movq (%rsi,%r8,8), %rax         # rax = data[i]
    incq (%rcx,%rax,8)              # hist[ data[i] ]++
    incq %r8
    jmp count_loop

count_done:
    ret
.size histogram, .-histogram

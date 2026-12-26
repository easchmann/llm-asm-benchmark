    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Clear the histogram array
    xor %eax, %eax               # bin index = 0
.Lclear_loop:
    cmp %rdx, %rax               # if bin index >= nbins, done
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)       # hist[bin_index] = 0
    inc %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count occurrences
    xor %eax, %eax               # data index = 0
.Lcount_loop:
    cmp %rdi, %rax               # if data index >= n, done
    jge .Lcount_done
    movq (%rsi,%rax,8), %r8      # load data[i]
    incq (%rcx,%r8,8)            # hist[data[i]]++
    inc %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram

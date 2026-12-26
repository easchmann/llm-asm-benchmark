.globl histogram
.text
histogram:
    # Arguments (System V x86-64):
    # %rdi = n (number of data elements)
    # %rsi = data (input array pointer)
    # %rdx = nbins (number of histogram bins)
    # %rcx = hist (output histogram array pointer)
    
    # Save parameters we need after using rdi/rcx for rep stosq
    movq %rdi, %r8         # r8 = n
    movq %rcx, %r9         # r9 = hist (save hist pointer)
    
    # Initialize hist array to 0 using rep stosq
    xorq %rax, %rax        # rax = 0 (fill value)
    movq %rcx, %rdi        # rdi = hist (destination for rep stosq)
    movq %rdx, %rcx        # rcx = nbins (count for rep stosq)
    rep stosq              # fill nbins quadwords with 0
    
    # Count occurrences: iterate through data and increment histogram
    xorq %r10, %r10        # r10 = 0 (data index counter)
    
count_loop:
    cmpq %r8, %r10         # compare current index with n
    jge count_done         # if index >= n, we're done
    
    movq (%rsi, %r10, 8), %rax     # rax = data[index]
    addq $1, (%r9, %rax, 8)        # hist[data[index]]++
    
    incq %r10              # increment index
    jmp count_loop
    
count_done:
    ret

.globl histogram
.text
histogram:
    # Arguments (System V x86-64 ABI):
    # %rdi = n (number of data elements)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (number of histogram bins)
    # %rcx = hist (pointer to histogram array)
    
    # Clear histogram: for (b = 0; b < nbins; b++) hist[b] = 0
    xorq %rax, %rax        # rax = 0 (value to write)
    xorq %r8, %r8          # r8 = 0 (bin counter)
    
clear_hist:
    cmpq %rdx, %r8         # compare r8 with nbins
    jge start_count        # if r8 >= nbins, start counting
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8               # r8++
    jmp clear_hist
    
start_count:
    # Count elements: for (i = 0; i < n; i++) hist[data[i]]++
    xorq %r9, %r9          # r9 = 0 (data index)
    
count_elements:
    cmpq %rdi, %r9         # compare r9 with n
    jge done               # if r9 >= n, we're done
    
    movq (%rsi, %r9, 8), %r10  # r10 = data[r9]
    incq (%rcx, %r10, 8)   # hist[data[r9]]++
    
    incq %r9               # r9++
    jmp count_elements
    
done:
    ret

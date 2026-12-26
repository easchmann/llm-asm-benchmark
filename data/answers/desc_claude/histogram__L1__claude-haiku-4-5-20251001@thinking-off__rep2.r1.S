.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    # We need to zero nbins elements (each 8 bytes)
    
    xorq %rax, %rax        # rax will hold 0
    xorq %r8, %r8          # r8 = loop counter for zeroing
    
    # Zero out the histogram array
.zero_loop:
    cmpq %rdx, %r8         # compare counter with nbins
    jge .zero_done
    movq $0, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8
    jmp .zero_loop
    
.zero_done:
    # Now process the data array and increment histogram
    xorq %r9, %r9          # r9 = loop counter for data
    
.histogram_loop:
    cmpq %rdi, %r9         # compare counter with n
    jge .histogram_done
    
    # Load data[r9]
    movq (%rsi, %r9, 8), %r10  # r10 = data[r9]
    
    # Increment hist[data[r9]]
    movq (%rcx, %r10, 8), %r11 # r11 = hist[r10]
    incq %r11              # r11++
    movq %r11, (%rcx, %r10, 8) # hist[r10] = r11
    
    incq %r9
    jmp .histogram_loop
    
.histogram_done:
    ret

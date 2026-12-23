.globl histogram
.text
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize hist array to zeros
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.init_loop:
    cmpq %rdx, %r8         # compare r8 with nbins
    jge .init_done
    movq $0, (%rcx, %r8, 8)   # hist[r8] = 0
    incq %r8
    jmp .init_loop
    
.init_done:
    # Process data array and increment histogram
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.process_loop:
    cmpq %rdi, %r8         # compare r8 with n
    jge .process_done
    
    movq (%rsi, %r8, 8), %r9   # r9 = data[r8]
    incq (%rcx, %r9, 8)        # hist[data[r8]]++
    
    incq %r8
    jmp .process_loop
    
.process_done:
    ret

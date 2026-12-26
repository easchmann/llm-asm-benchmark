.text
.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # Clear histogram: set all nbins elements to 0
    xor %r8, %r8
    
.L_clear:
    cmp %rdx, %r8
    jge .L_clear_end
    movq $0, (%rcx, %r8, 8)
    inc %r8
    jmp .L_clear
    
.L_clear_end:
    # Process data: for each element, increment corresponding histogram bin
    xor %r8, %r8
    
.L_process:
    cmp %rdi, %r8
    jge .L_process_end
    
    # Load data[i] into r9
    movq (%rsi, %r8, 8), %r9
    
    # Increment hist[data[i]]
    addq $1, (%rcx, %r9, 8)
    
    inc %r8
    jmp .L_process
    
.L_process_end:
    ret

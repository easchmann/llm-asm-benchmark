.globl histogram

histogram:
    # Arguments (System V AMD64 calling convention):
    # rdi = n (number of elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer (output array)
    
    # Save arguments in temporary registers (r8-r11 are caller-saved)
    movq %rdi, %r8          # r8 = n
    movq %rsi, %r9          # r9 = data pointer
    movq %rdx, %r10         # r10 = nbins
    movq %rcx, %r11         # r11 = hist pointer
    
    # Zero the histogram array using rep stosq
    movq %r11, %rdi         # rdi = destination for rep stosq
    xorq %rax, %rax         # rax = 0 (value to store)
    movq %r10, %rcx         # rcx = count (nbins)
    rep stosq               # Store rax to [rdi] nbins times
    
    # Process data array and update histogram counts
    xorq %rsi, %rsi         # rsi = loop counter
    
.loop:
    cmpq %r8, %rsi          # if (counter >= n) exit loop
    jge .done
    
    movq (%r9, %rsi, 8), %rax       # rax = data[counter]
    addq $1, (%r11, %rax, 8)        # hist[data[counter]]++
    
    incq %rsi
    jmp .loop
    
.done:
    ret

.globl histogram

histogram:
    # Arguments (System V AMD64 calling convention):
    # rdi = n (number of elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer (output array)
    
    # Save arguments in temporary registers (r8-r11 are caller-saved)
    mov r8, rdi          # r8 = n
    mov r9, rsi          # r9 = data pointer
    mov r10, rdx         # r10 = nbins
    mov r11, rcx         # r11 = hist pointer
    
    # Zero the histogram array using rep stosq
    # This is more efficient than a manual loop
    mov rdi, r11         # rdi = destination for rep stosq
    xor rax, rax         # rax = 0 (value to store)
    mov rcx, r10         # rcx = count (nbins)
    rep stosq            # Store rax to [rdi] nbins times
    
    # Process data array and update histogram counts
    xor rsi, rsi         # rsi = loop counter
    
.loop:
    cmp rsi, r8          # if (counter >= n) exit loop
    jge .done
    
    mov rax, [r9 + rsi*8]       # rax = data[counter]
    add qword [r11 + rax*8], 1  # hist[data[counter]]++
    
    inc rsi
    jmp .loop
    
.done:
    ret

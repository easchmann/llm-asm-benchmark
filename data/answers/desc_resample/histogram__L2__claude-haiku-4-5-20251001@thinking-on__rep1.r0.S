.text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins
    # rcx = hist pointer
    
    # First, zero out the hist array
    xor %r8, %r8        # counter for hist initialization
    
histogram_zero_loop:
    cmp %rdx, %r8       # if r8 >= nbins, done zeroing
    jge data_loop_start
    
    movq $0, (%rcx, %r8, 8)
    addq $1, %r8
    jmp histogram_zero_loop
    
data_loop_start:
    xor %r9, %r9        # counter for data
    
loop_data:
    cmp %rdi, %r9       # if r9 >= n, done
    jge done
    
    movq (%rsi, %r9, 8), %rax    # Load data[r9]
    addq $1, (%rcx, %rax, 8)     # Increment hist[data[r9]]
    
    addq $1, %r9
    jmp loop_data
    
done:
    ret

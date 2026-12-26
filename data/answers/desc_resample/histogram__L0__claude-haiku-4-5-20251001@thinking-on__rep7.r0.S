.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # Zero out hist array: hist[b] = 0 for b = 0 to nbins-1
    xor %r9, %r9          # r9 = 0
    xor %rax, %rax        # rax = loop counter for zeroing
    
.zero_loop:
    cmp %rdx, %rax        # compare counter to nbins
    jge .done_zero        # exit loop if rax >= rdx
    movq %r9, (%rcx, %rax, 8)  # hist[rax] = 0
    inc %rax
    jmp .zero_loop
    
.done_zero:
    # Count occurrences: for each data[i], increment hist[data[i]]
    xor %rax, %rax        # rax = loop counter for data array
    
.count_loop:
    cmp %rdi, %rax        # compare counter to n
    jge .done_count       # exit loop if rax >= rdi
    
    # Load data[rax] into r8
    movq (%rsi, %rax, 8), %r8
    
    # Increment hist[data[rax]]
    addq $1, (%rcx, %r8, 8)
    
    inc %rax
    jmp .count_loop
    
.done_count:
    ret

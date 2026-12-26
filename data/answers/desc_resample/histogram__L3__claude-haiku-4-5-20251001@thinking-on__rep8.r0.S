.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of histogram bins)
    # rcx = hist pointer (output array)
    
    # First, zero out the hist array
    # hist needs nbins * 8 bytes cleared
    cmp $0, %rdx
    jle done
    
    mov %rdx, %r8       # r8 = nbins (loop counter for zeroing)
    mov %rcx, %r9       # r9 = current pointer in hist array
    
zero_loop:
    movq $0, (%r9)
    addq $8, %r9
    decq %r8
    jnz zero_loop
    
    # Now iterate through data array and increment histogram bins
    cmp $0, %rdi
    jle done
    
    xor %r9, %r9        # r9 = index into data array
    
process_loop:
    movq (%rsi,%r9,8), %rax    # rax = data[r9]
    addq $1, (%rcx,%rax,8)     # hist[data[r9]]++
    incq %r9
    cmp %rdi, %r9
    jl process_loop
    
done:
    ret

.globl histogram
.text
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to const long array of size n)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to long array of size nbins for output)
    
    # Clear hist array
    xor %r8, %r8              # r8 = 0 (counter)
clear_loop:
    cmp %rdx, %r8             # compare r8 with nbins
    jge clear_done            # exit clear loop if r8 >= nbins
    movq $0, (%rcx,%r8,8)     # hist[r8] = 0
    inc %r8                   # r8++
    jmp clear_loop
    
clear_done:
    # Iterate through data and update hist
    xor %r8, %r8              # r8 = 0 (counter for data)
    
iterate_loop:
    cmp %rdi, %r8             # compare r8 with n
    jge iterate_done          # exit iterate loop if r8 >= n
    
    movq (%rsi,%r8,8), %r9    # r9 = data[r8]
    addq $1, (%rcx,%r9,8)     # hist[data[r8]]++
    inc %r8                   # r8++
    jmp iterate_loop
    
iterate_done:
    ret

.text
.globl histogram
histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array, output)
    
    # Initialize hist array to 0
    xor %r8, %r8              # r8 = 0 (loop counter)
    xor %rax, %rax            # rax = 0 (value to store)
    
init_loop:
    cmp %rdx, %r8             # compare r8 with nbins
    jge count_loop_init       # exit init loop if r8 >= nbins
    movq %rax, (%rcx, %r8, 8) # hist[r8] = 0
    inc %r8
    jmp init_loop
    
count_loop_init:
    xor %r8, %r8              # r8 = 0 (data array counter)
    
count_loop:
    cmp %rdi, %r8             # compare r8 with n
    jge done                  # exit count loop if r8 >= n
    
    movq (%rsi, %r8, 8), %rax # rax = data[r8]
    addq $1, (%rcx, %rax, 8)  # hist[rax]++
    
    inc %r8
    jmp count_loop
    
done:
    ret

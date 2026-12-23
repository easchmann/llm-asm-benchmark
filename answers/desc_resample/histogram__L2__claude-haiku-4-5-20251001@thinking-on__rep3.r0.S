.globl histogram
histogram:
    # Save n and hist pointer since we'll modify rdi and rcx for rep stosq
    mov %rdi, %r8       # r8 = n
    mov %rcx, %r9       # r9 = hist
    
    # Initialize histogram to 0 using rep stosq
    # rep stosq requires: rdi = destination, rcx = count, rax = value
    mov %rcx, %rdi      # rdi = hist
    mov %rdx, %rcx      # rcx = nbins
    xor %rax, %rax      # rax = 0
    rep stosq           # write 0 to hist[0..nbins-1]
    
    # Count occurrences: iterate through data array
    xor %r10, %r10      # i = 0
    
.L_loop:
    cmp %r8, %r10       # compare i with n
    jge .L_done         # if i >= n, exit
    
    mov (%rsi, %r10, 8), %r11   # r11 = data[i]
    incq (%r9, %r11, 8)         # hist[data[i]]++
    
    incq %r10           # i++
    jmp .L_loop
    
.L_done:
    ret

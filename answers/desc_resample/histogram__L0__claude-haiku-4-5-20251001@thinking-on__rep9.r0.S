.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # Initialize hist to 0
    xorq %r8, %r8
    pxor %xmm0, %xmm0
    
.L_init_loop:
    leaq 2(%r8), %r10
    cmpq %rdx, %r10
    jg .L_init_cleanup
    
    movdqa %xmm0, (%rcx, %r8, 8)
    addq $2, %r8
    jmp .L_init_loop
    
.L_init_cleanup:
    cmpq %rdx, %r8
    jge .L_init_done
    movq $0, (%rcx, %r8, 8)
    incq %r8
    jmp .L_init_cleanup
    
.L_init_done:
    # Process data array and update histogram
    xorq %r9, %r9
    
.L_process_loop:
    cmpq %rdi, %r9
    jge .L_process_done
    
    movq (%rsi, %r9, 8), %r10
    addq $1, (%rcx, %r10, 8)
    
    incq %r9
    jmp .L_process_loop
    
.L_process_done:
    ret

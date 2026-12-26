.global histogram

/* 
 * void histogram(long n, const long *data, long nbins, long *hist)
 * 
 * rdi = n (number of elements in data)
 * rsi = data (pointer to input array)
 * rdx = nbins (number of bins)
 * rcx = hist (pointer to output histogram)
 */

histogram:
    push %rbp
    mov %rsp, %rbp
    
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */
    
    /* Initialize hist to zeros: clear nbins*8 bytes */
    mov %rcx, %rax        /* rax = hist pointer */
    xor %r8, %r8          /* r8 = 0 (loop counter) */
    
.zero_loop:
    cmp %r8, %rdx         /* if r8 >= rdx, done */
    jge .zero_done
    movq $0, (%rax, %r8, 8)  /* hist[r8] = 0 */
    inc %r8
    jmp .zero_loop
    
.zero_done:
    /* Now count elements */
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */
    
    xor %r8, %r8          /* r8 = loop counter (i = 0) */
    
.count_loop:
    cmp %r8, %rdi         /* if i >= n, exit loop */
    jge .count_done
    
    /* Load data[i] */
    mov (%rsi, %r8, 8), %r9   /* r9 = data[i] */
    
    /* Increment hist[data[i]] */
    addq $1, (%rcx, %r9, 8)   /* hist[data[i]]++ */
    
    inc %r8
    jmp .count_loop
    
.count_done:
    pop %rbp
    ret

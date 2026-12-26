.global histogram

/* 
 * void histogram(long n, const long *data, long nbins, long *hist)
 * 
 * rdi = n (number of elements in data)
 * rsi = data (pointer to input array)
 * rdx = nbins (number of bins)
 * rcx = hist (pointer to output histogram)
 *
 * Algorithm:
 * 1. Initialize hist array to all zeros
 * 2. Iterate through data array
 * 3. For each element, increment the corresponding bin in hist
 */

histogram:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */
    
    /* Check if nbins <= 0 (shouldn't happen per spec, but be safe) */
    cmp $0, %rdx
    jle .done
    
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .skip_counting
    
    /* Initialize hist to zeros */
    /* We need to zero out nbins*8 bytes starting at hist */
    mov %rcx, %rax        /* rax = hist pointer */
    mov %rdx, %rbx        /* rbx = nbins */
    xor %r8, %r8          /* r8 = 0 for zeroing */
    
.zero_loop:
    cmp %r8, %rbx
    jle .zero_done
    mov $0, (%rax, %r8, 8)  /* hist[i] = 0 */
    inc %r8
    jmp .zero_loop
    
.zero_done:
    /* Now count elements */
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */
    
    xor %r8, %r8          /* r8 = loop counter (i = 0) */
    
.count_loop:
    cmp %r8, %rdi         /* if i >= n, exit loop */
    jle .count_done
    
    /* Load data[i] */
    mov (%rsi, %r8, 8), %r9   /* r9 = data[i] */
    
    /* Increment hist[data[i]] */
    mov (%rcx, %r9, 8), %r10  /* r10 = hist[data[i]] */
    inc %r10
    mov %r10, (%rcx, %r9, 8)  /* hist[data[i]] = r10 */
    
    inc %r8
    jmp .count_loop
    
.count_done:
.skip_counting:
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

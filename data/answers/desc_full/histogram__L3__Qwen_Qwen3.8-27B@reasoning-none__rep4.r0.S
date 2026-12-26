    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Initialize all bins to 0
    # We need to zero out hist[0..nbins-1]
    # Each long is 8 bytes

    # Let's zero the hist array
    mov     r8, rdx              # r8 = nbins (number of bins)
    mov     r9, rcx              # r9 = hist pointer
    mov     r10, r8              # r10 = remaining elements to zero
    # Zero using 8-byte stores (or more with SSE/AVX)
    # Let's use SSE to zero 16 bytes at a time for efficiency, but we need to handle alignment
    
    # Actually, let's just do a simple loop to zero the array
    # We'll use movq with zero register
    xor     eax, eax
    movq    $0, %rax
zero_loop:
    test    r10, r10
    jle     .Lzero_done
    # Store 0 at [r9], increment r9, decrement r10
    movq    %rax, 0(%r9)
    addq    $8, %r9
    decq    %r10
    jmp     zero_loop

.Lzero_done:
    # Now count occurrences
    # For each value in data[0..n-1], do hist[value]++
    
    # rdi = n
    # rsi = data
    # rcx = hist (still valid, we saved in r9 but let's restore)
    mov     r9, rcx              # rcx = hist again
    
    # Main counting loop
    # We iterate through data, for each element x, we do hist[x] += 1
    # x is a long, so we load it, use it as index
    
    # rdi = n (count)
    # rsi = data pointer
    # rcx = hist pointer
    
    # Let's unroll a bit or just do a simple loop
    # Simple approach: load each data element, use it as index into hist
    
    # We need to be careful: data[i] is a long (64-bit), used as index
    # index = data[i], then hist[index] += 1
    
    # Load data[i] into a register
    # The value is between 0 and nbins-1, so it's a valid index
    
    # Loop:
    #   test rdi, rdi
    #   jle .Ldone
    #   load data value from [rsi]
    #   use it as index to increment hist
    #   rsi += 8
    #   rdi -= 1
    
    # For incrementing hist[x]:
    #   We need to compute address: rcx + x*8
    #   Then load, add 1, store
    
    # Since x is a 64-bit value (but actually a small non-negative integer less than nbins),
    # we can use it as a scale-8 index
    
    # However, x could be up to 2^63-1 in theory, but guaranteed < nbins which fits in reasonable range
    # We'll use the index directly
    
.Lcount_loop:
    test    rdi, rdi
    jle     .Lcount_done
    
    # Load data value
    movq    0(%rsi), %rax
    # Increment hist[rax]
    # Address = rcx + rax*8
    leaq    0(%rcx,%rax,8), %rdx
    # Load current value, add 1, store
    movq    (%rdx), %rax
    addq    $1, %rax
    movq    %rax, (%rdx)
    
    # Advance
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lcount_loop

.Lcount_done:
    ret

    .size histogram, .-histogram

.globl lower_bound
.text
lower_bound:
    # Function: void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements in sorted)
    #   rsi = sorted (pointer to sorted array)
    #   rdx = q (number of keys)
    #   rcx = keys (pointer to keys array)
    #   r8  = idx (pointer to output array)
    
    push %rbx           # Save callee-saved register
    
    xor %r9, %r9        # t = 0 (outer loop counter)
    
.L_outer_loop:
    cmp %r9, %rdx       # Compare t with q
    jle .L_done         # if (t >= q) exit outer loop
    
    # Load keys[t] into r10
    mov (%rcx, %r9, 8), %r10
    
    # Initialize binary search variables
    xor %r11, %r11      # lo = 0
    mov %rdi, %rax      # hi = n
    
.L_inner_loop:
    cmp %r11, %rax      # Compare lo with hi
    jle .L_inner_done   # if (lo >= hi) exit binary search
    
    # Calculate mid = lo + (hi - lo) / 2
    mov %rax, %rbx      # rbx = hi
    sub %r11, %rbx      # rbx = hi - lo
    shr $1, %rbx        # rbx = (hi - lo) / 2
    add %r11, %rbx      # rbx = mid
    
    # Compare sorted[mid] with keys[t]
    cmp %r10, (%rsi, %rbx, 8)  # Compute sorted[mid] - keys[t]
    jl .L_set_lo        # if (sorted[mid] < keys[t]) go to .L_set_lo
    
    # sorted[mid] >= keys[t]: hi = mid
    mov %rbx, %rax
    jmp .L_inner_loop
    
.L_set_lo:
    # sorted[mid] < keys[t]: lo = mid + 1
    lea 1(%rbx), %r11
    jmp .L_inner_loop
    
.L_inner_done:
    # Store result: idx[t] = lo
    mov %r11, (%r8, %r9, 8)
    
    # Next iteration
    inc %r9             # t++
    jmp .L_outer_loop
    
.L_done:
    pop %rbx            # Restore callee-saved register
    ret

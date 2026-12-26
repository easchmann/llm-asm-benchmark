    .section .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    mov rax, rdi          # rax = n
    # Compute end of vector part: n & -4
    and rcx, rax, -4      # rcx = n & -4 (end of vector loop)
    
    # Broadcast scalar a to ymm0
    vmovsd xmm1, xmm0     # xmm1 = a
    vbroadcastsd ymm0, xmm1  # ymm0 = [a, a, a, a]
    
    # Vector loop: process 4 doubles at a time
    # i goes from 0 to rcx, step 4
    # Using a counter: we have rcx elements to process (which is n & -4)
    # Let's use a different approach: use rcx as the count of remaining elements in vector part
    
    # Actually, let me restructure:
    # rax = n
    # rcx = n & -4 (number of elements in vector part)
    
    # Vector loop
    test rcx, rcx
    jz .scalar_loop_start  # if no vector part, skip to scalar loop
    
    # Vector loop: process 4 elements at a time
    # rcx holds the number of elements still to process in vector part
    # We need to be careful: we're using rcx as a count
    mov r8, rcx           # r8 = number of elements in vector part (n & -4)
    
    # Loop: process 4 elements per iteration
    .vector_loop:
        # Load 4 doubles from x + 8*i, where i = r8 - 4 for the current chunk
        # Actually, let's use a different counter approach
        # Let's use r9 as the current offset
    
    # Let me redo this more carefully
    # We want to process elements 0..(n&-4)-1 in groups of 4
    # Let's use rdx as the count of 4-element groups
    
    and rdx, rax, -4      # rdx = n & -4 (total elements in vector part)
    cmp rdx, 0
    je .scalar_loop_start
    
    # rdx holds the total number of elements to process in vector part
    # We'll process 4 at a time
    # Use a loop counter
    # Actually, let me use a simpler approach with a while loop style
    
    # Let's restart the vector part with a cleaner approach
    # rdx = n & -4, the number of elements in the vector portion
    # We need to iterate while rdx > 0, processing 4 at a time
    
    # Hmm, let me just use a simple decrementing loop
    # We'll process from the end to avoid dealing with the start offset
    
    # Actually, let's just do it forward with an index
    # Use rsi for x pointer, we'll advance it
    # But we need to be careful about the tail
    
    # Let me use this approach:
    # - Process vector part (multiples of 4)
    # - Process scalar part (remainder)
    
    # Vector part
    # rax = n, rdx = n & -4
    # We want to do rdx/4 iterations of 4-element operations
    
    # Let's use r8 as the counter for number of 4-element groups
    mov r8, rdx
    shr r8, 2             # r8 = (n & -4) / 4 = number of vector iterations
    
    # x is in rsi
    test r8, r8
    jz .scalar_loop_start  # if no vector iterations, skip
    
    .vec_loop:
        vmovupd ymm1, 0(rsi)       # load 4 doubles from x[i..i+3]
        vmulpd  ymm1, ymm1, ymm0   # multiply by a
        vmovupd 0(rsi), ymm1       # store back
        add rsi, 32                 # advance by 4 * 8 = 32 bytes
        dec r8
        jnz .vec_loop
    
    # Now rsi points to x + 4*floor(n/4) = x + (n & -4)
    # Remaining elements: n - (n & -4) = n % 4
    # Compute remaining count
    mov rax, rdi          # rax = n (reload since we may have modified things)
    and r9, rax, 3        # r9 = n % 4 (number of remaining scalar elements)
    
    .scalar_loop_start:
    # If we came from vector loop, rsi points to the start of scalar part
    # If we skipped vector loop, rsi still points to x[0]
    # We need to handle the case where vector loop was skipped
    # In that case, rsi = x, and r9 = n (since n < 4)
    # Wait, if n < 4, then n & -4 = 0, so rdx = 0, r8 = 0, we skip vector loop
    # rsi still = x, r9 = n & 3 = n (since n < 4)
    # That works.
    
    test r9, r9
    jz .done
    
    # Scalar loop: process r9 elements one at a time
    .scalar_loop:
        vmulsd xmm1, (rsi), xmm0   # xmm1 = x[i] * a
        vmovsd (rsi), xmm1         # store back
        add rsi, 8
        dec r9
        jnz .scalar_loop
    
    .done:
    vzeroupper
    ret
    .size scal, .-scal

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V ABI):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save arguments we need across the loops
    # We'll use:
    #   r8  = n
    #   r9  = data pointer
    #   r10 = hist pointer
    #   r11 = nbins
    mov     r8, rdi           # r8 = n
    mov     r9, rsi           # r9 = data
    mov     r10, rcx          # r10 = hist
    mov     r11, rdx          # r11 = nbins

    # Step 1: Clear hist[0..nbins-1] to 0
    # Use rep stosq: 
    #   rdi = destination (hist)
    #   rcx = count (nbins)
    #   eax = value to store (0)
    mov     rdi, r10          # rdi = hist
    mov     rcx, r11          # rcx = nbins
    xor     eax, eax          # value to store is 0
    rep stosq                 # zeroes nbins qwords at [rdi], rdi += 8*nbins

    # After rep stosq:
    # rdi = hist + 8*nbins (we don't need it)
    # rcx = 0

    # Step 2: Count
    # for i = 0; i < n; i++:
    #     val = data[i]
    #     hist[val] += 1

    xor     rax, rax          # rax = index i = 0

.count_loop:
    cmp     rax, r8           # compare i with n
    jae     .done             # if i >= n, we're done

    # Load data[i]
    mov     r11, [r9 + rax*8]   # r11 = data[i]

    # Increment hist[r11]
    # Use lock incq to atomically increment (not strictly needed here since single thread,
    # but safe)
    lock incq [r10 + r11*8]

    inc     rax
    jmp     .count_loop

.done:
    ret

    .size histogram, .-histogram

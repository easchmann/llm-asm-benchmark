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
    movq    r8, rdi           # r8 = n
    movq    r9, rsi           # r9 = data
    movq    r10, rcx          # r10 = hist
    movq    r11, rdx          # r11 = nbins

    # Step 1: Clear hist[0..nbins-1] to 0
    # Use rep stosq: 
    #   rdi = destination (hist)
    #   rcx = count (nbins)
    #   eax = value to store (0)
    movq    rdi, r10          # rdi = hist
    movq    rcx, r11          # rcx = nbins
    xorl    eax, eax          # value to store is 0
    rep stosq                 # zeroes nbins qwords at [rdi], rdi += 8*nbins

    # After rep stosq:
    # rdi = hist + 8*nbins (we don't need it)
    # rcx = 0

    # Step 2: Count
    # for i = 0; i < n; i++:
    #     val = data[i]
    #     hist[val] += 1

    xorl    eax, eax          # rax = index i = 0

.count_loop:
    cmpq    rax, r8           # compare i with n
    jae     .done             # if i >= n, we're done

    # Load data[i]
    movq    r11, [r9 + rax*8]   # r11 = data[i]

    # Increment hist[r11]
    incq    [r10 + r11*8]

    incq    rax
    jmp     .count_loop

.done:
    ret

    .size histogram, .-histogram

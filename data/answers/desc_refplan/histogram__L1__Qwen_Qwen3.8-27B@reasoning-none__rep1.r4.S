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
    mov     %rdi, %r8           # r8 = n
    mov     %rsi, %r9           # r9 = data
    mov     %rcx, %r10          # r10 = hist
    mov     %rdx, %r11          # r11 = nbins

    # Step 1: Clear hist[0..nbins-1] to 0
    # Use rep stosq:
    #   rdi = destination (hist)
    #   rcx = count (nbins)
    #   eax = value to store (0)
    mov     %r10, %rdi          # rdi = hist
    mov     %r11, %rcx          # rcx = nbins
    xor     %eax, %eax          # value to store is 0
    rep stosq                   # zeroes nbins qwords at [rdi], rdi += 8*nbins

    # After rep stosq:
    # rdi = hist + 8*nbins (we don't need it)
    # rcx = 0

    # Step 2: Count
    # for i = 0; i < n; i++:
    #     val = data[i]
    #     hist[val] += 1

    xor     %eax, %eax          # rax = index i = 0

.count_loop:
    cmp     %rax, %r8           # compare i with n
    jae     .done               # if i >= n, we're done

    # Load data[i]
    mov     (%r9, %rax, 8), %r11   # r11 = data[i]

    # Increment hist[r11]
    incl    (%r10, %r11, 8)        # hist[val] += 1

    inc     %rax
    jmp     .count_loop

.done:
    ret

    .size histogram, .-histogram

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data (const long *)
    #   rdx = nbins
    #   rcx = hist (long *)

    # We'll use:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist
    # rax = loop counter
    # r8 = temporary for data values
    # r9 = saved n

    # Clear hist: for b = 0; b < nbins; b++ hist[b] = 0
    mov     rax, rcx           # rax = pointer to hist[b]
    mov     r9, rdx            # r9 = nbins

.Lclear_hist:
    test    r9, r9
    jle     .Lclear_done
    movq    $0, (rax)          # hist[b] = 0
    add     rax, 8
    dec     r9
    jmp     .Lclear_hist
.Lclear_done:

    # Count: for i = 0; i < n; i++ hist[data[i]] += 1
    mov     rax, rsi           # rax = pointer to data[i]
    mov     r9, rdi            # r9 = n

.Lcount:
    test    r9, r9
    jle     .Lcount_done
    mov     r8, (rax)          # r8 = data[i]
    incq    (rcx, r8, 8)       # hist[data[i]] += 1
    add     rax, 8
    dec     r9
    jmp     .Lcount
.Lcount_done:

    ret

    .size histogram, .-histogram

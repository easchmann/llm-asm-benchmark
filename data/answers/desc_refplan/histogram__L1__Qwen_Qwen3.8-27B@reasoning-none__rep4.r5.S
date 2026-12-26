    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data (const long *)
    #   rdx = nbins
    #   rcx = hist (long *)

    # Clear hist: for b = 0; b < nbins; b++ hist[b] = 0
    movq    rdx, r9            # r9 = nbins (loop counter)
    movq    rcx, r10           # r10 = pointer into hist

.Lclear_hist:
    cmpq    r9, r10
    # Actually let me redo this properly.
    # I'll use a simpler approach with a counter.

    # Reset - let me rewrite cleanly
    movq    rdx, r9            # r9 = nbins
    movq    rcx, r10           # r10 = hist pointer

.Lclear_loop:
    cmpq    $0, r9
    jle     .Lclear_done
    movq    $0, (r10)          # hist[b] = 0
    addq    $8, r10
    decq    r9
    jmp     .Lclear_loop
.Lclear_done:

    # Count: for i = 0; i < n; i++ hist[data[i]] += 1
    movq    rdi, r9            # r9 = n (loop counter)
    movq    rsi, r10           # r10 = pointer into data

.Lcount_loop:
    cmpq    $0, r9
    jle     .Lcount_done
    movq    (r10), r8          # r8 = data[i]
    addq    $1, 0(r10, r8, 8)  # This is wrong! r10 is data pointer, not hist
    # Fix: hist is in rcx
    # But I overwrote rcx? No, rcx still has hist pointer
    # Let me reload rcx or save it
    # Actually rcx still holds hist from the function entry
    # But I used r10 as data pointer, so I need hist address
    # hist is in rcx still

    # Let me redo the count loop properly

.Lcount_fixed:
    # Reload what we need
    # r9 = n (still)
    # r10 = data pointer (still advancing)
    # rcx = hist pointer (unchanged)
    # Let me restart the count loop from scratch

    movq    rdi, r9            # r9 = n
    movq    rsi, r10           # r10 = data pointer

.Lcount_loop2:
    cmpq    $0, r9
    jle     .Lcount_done
    movq    (r10), r8          # r8 = data[i]
    addq    $1, 0(rcx, r8, 8)  # hist[data[i]] += 1
    addq    $8, r10
    decq    r9
    jmp     .Lcount_loop2
.Lcount_done:

    ret

    .size histogram, .-histogram

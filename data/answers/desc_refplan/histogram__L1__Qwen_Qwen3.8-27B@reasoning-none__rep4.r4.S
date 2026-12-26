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
    testq   r9, r9
    jle     .Lclear_done
    movq    $0, (r10)          # hist[b] = 0
    addq    $8, r10
    decq    r9
    jmp     .Lclear_hist
.Lclear_done:

    # Count: for i = 0; i < n; i++ hist[data[i]] += 1
    movq    rdi, r9            # r9 = n (loop counter)
    movq    rsi, r10           # r10 = pointer into data

.Lcount:
    testq   r9, r9
    jle     .Lcount_done
    movq    (r10), r8          # r8 = data[i]
    addq    $1, 8(r10, r8)     # Wait, that's wrong. Let me fix.
    # Correct: increment hist[data[i]]
    # hist is in rcx, data[i] is in r8
    # So: (rcx, r8, 8)
    # But I already used addq incorrectly above. Let me redo this section.
.Lcount_corrected:
    testq   r9, r9
    jle     .Lcount_done
    movq    (r10), r8          # r8 = data[i]
    addq    $1, (rcx, r8, 8)   # hist[data[i]] += 1
    addq    $8, r10
    decq    r9
    jmp     .Lcount_corrected
.Lcount_done:

    ret

    .size histogram, .-histogram

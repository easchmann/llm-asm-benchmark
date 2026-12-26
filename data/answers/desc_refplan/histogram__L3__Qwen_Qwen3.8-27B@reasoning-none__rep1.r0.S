    .globl histogram
    .text
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # First, clear the histogram: set all nbins counters to 0
    # We'll use a loop to zero out hist[0..nbins-1]
    movq    $0, rax              # rax = index for clearing loop
    xorq    r8, r8               # r8 = 0, value to store
clear_loop:
    testq   rdx, rdx
    jle     clear_done
    movq    r8, 0(8*rax, rcx)    # hist[rax] = 0
    incq    rax
    # Decrement rdx? No, we need rdx for later. Let's use a different approach.
    # Actually, we need to preserve nbins. Let me restructure.

    # Let me redo this properly.
    # Save nbins in a register that we won't clobber.
    # Actually, per the plan, rdx holds nbins. Let's use a different counter.
    # Let me restart the approach:

    # Clear hist:
    movq    rdx, r10             # r10 = nbins (preserve)
    movq    $0, rax              # rax = 0, index
    xorl    r8d, r8d             # r8 = 0
clear_loop2:
    cmpq    r10, rax
    jge     clear_done
    movq    r8, 0(8*rax, rcx)    # hist[rax] = 0
    incq    rax
    jmp     clear_loop2
clear_done:
    # Now r10 = nbins, rcx = hist, rsi = data, rdi = n

    # Count loop: for each element in data, increment hist[value]
    movq    $0, rax              # rax = i = 0
count_loop:
    cmpq    rdi, rax             # compare i with n
    jge     count_done
    movq    0(8*rax, rsi), r8    # r8 = data[i]
    incq    0(8*r8, rcx)         # hist[r8]++
    incq    rax
    jmp     count_loop
count_done:
    ret

    .size histogram, .-histogram

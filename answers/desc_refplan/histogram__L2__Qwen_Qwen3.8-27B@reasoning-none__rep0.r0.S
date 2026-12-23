    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist array
    xorl    %r8d, %r8d        # r8 = 0, bin index for clearing

.Lclear_hist:
    cmpq    %rdx, %r8         # if r8 >= nbins, done
    jge     .Lclear_done
    movq    $0, 8*(%r8, %rcx, 1)   # hist[r8] = 0
    incq    %r8
    jmp     .Lclear_hist

.Lclear_done:
    # Count elements
    xorl    %r8d, %r8d        # r8 = 0, data index
    movq    %rdi, %rax        # rax = n

.Lcount_loop:
    cmpq    %rax, %r8         # if r8 >= n, done
    jge     .Ldone

    # Load data[r8] into rdx
    movq    8*(%r8, %rsi, 1), %rdx   # rdx = data[r8]
    
    # Increment hist[rdx]
    # Address of hist[rdx] = rcx + rdx * 8
    # In AT&T: (%rcx, %rdx, 8)
    leaq    (%rcx, %rdx, 8), %r9     # r9 = &hist[rdx]
    incq    0(%r9)                     # hist[rdx]++

    incq    %r8
    jmp     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram

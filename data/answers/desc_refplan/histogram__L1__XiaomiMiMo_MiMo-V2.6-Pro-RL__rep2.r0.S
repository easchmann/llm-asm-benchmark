    .text
    .globl histogram
    .type histogram, @function
histogram:
    # System V ABI:
    #   rdi = n, rsi = data, rdx = nbins, rcx = hist
    # rax = loop index, r8 = current data value
    #
    # No caller-saved registers need to be preserved (leaf function,
    # no calls), so nothing is pushed to the stack.

    # ---------- 1) clear hist[0 .. nbins-1] to 0 ----------
    xorl    %eax, %eax              # b = 0
.Lclear:
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    incq    %rax                    # ++b
    cmpq    %rdx, %rax
    jb      .Lclear                 # while (b < nbins)

    # ---------- 2) count: hist[data[i]]++ ----------
    xorl    %eax, %eax              # i = 0
.Lcount:
    movq    (%rsi,%rax,8), %r8      # r8 = data[i]  (guaranteed 0 <= r8 < nbins)
    incq    (%rcx,%r8,8)            # hist[data[i]]++
    incq    %rax                    # ++i
    cmpq    %rdi, %rax
    jb      .Lcount                 # while (i < n)

    # ---------- 3) done ----------
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits

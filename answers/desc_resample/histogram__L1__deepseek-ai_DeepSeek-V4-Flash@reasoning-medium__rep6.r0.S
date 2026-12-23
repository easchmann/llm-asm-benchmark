.text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # ------------------------------------------------------------
    # Zero out the hist array: hist[i] = 0 for i = 0 .. nbins-1
    # ------------------------------------------------------------
    movq   %rdx, %rax              # rax = nbins
    vpxor  %ymm0, %ymm0, %ymm0     # ymm0 = all zeros
    movq   %rcx, %r8               # r8 points to start of hist

.Lzero_ge4:
    cmpq   $4, %rax                # while (nbins >= 4)
    jb     .Lzero_tail
    vmovdqu %ymm0, (%r8)           # store 4 longs
    addq   $32, %r8
    subq   $4, %rax
    jmp    .Lzero_ge4

.Lzero_tail:
    testq  %rax, %rax
    jz     .Lzero_done
.Lzero_tail_loop:
    movq   $0, (%r8)               # store one zero long
    addq   $8, %r8
    decq   %rax
    jnz    .Lzero_tail_loop
.Lzero_done:

    # ------------------------------------------------------------
    # Increment hist[data[i]] for each i in [0, n)
    # ------------------------------------------------------------
    xorl   %r11d, %r11d           # i = 0 (r11 is loop counter)

.Linc_loop:
    cmpq   %rdi, %r11             # while (i < n)
    jge    .Linc_done
    movq   (%rsi,%r11,8), %r10    # r10 = data[i]
    incq   (%rcx,%r10,8)          # hist[data[i]]++
    incq   %r11
    jmp    .Linc_loop

.Linc_done:
    ret

.size histogram, .-histogram

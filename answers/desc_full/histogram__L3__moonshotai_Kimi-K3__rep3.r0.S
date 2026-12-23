    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Arguments (System V AMD64):
       rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Zero the histogram bins: hist[0 .. nbins-1] = 0 */
    xor   %eax, %eax
    xor   %r8d, %r8d
.Lzero_loop:
    cmp   %rdx, %r8
    jae   .Lzero_done
    mov   %rax, (%rcx,%r8,8)
    inc   %r8
    jmp   .Lzero_loop
.Lzero_done:

    /* Count occurrences: for each i, hist[data[i]]++ */
    xor   %r8d, %r8d
.Lcount_loop:
    cmp   %rdi, %r8
    jae   .Lcount_done
    mov   (%rsi,%r8,8), %r9
    incq  (%rcx,%r9,8)
    inc   %r8
    jmp   .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits

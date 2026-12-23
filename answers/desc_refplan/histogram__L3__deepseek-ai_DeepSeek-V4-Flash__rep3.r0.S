/* 
 * histogram: counts occurrences of each value in data
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Zero out hist */
    xor %eax, %eax              /* bin index b = 0 */
.Lzero_loop:
    cmp %rdx, %rax              /* b < nbins? */
    jge .Lzero_done
    movq $0, (%rcx,%rax,8)      /* hist[b] = 0 */
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    /* Count occurrences */
    xor %eax, %eax              /* data index i = 0 */
.Lcount_loop:
    cmp %rdi, %rax              /* i < n? */
    jge .Lcount_done
    mov (%rsi,%rax,8), %r8      /* r8 = data[i] */
    incq (%rcx,%r8,8)           /* hist[data[i]]++ */
    inc %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram

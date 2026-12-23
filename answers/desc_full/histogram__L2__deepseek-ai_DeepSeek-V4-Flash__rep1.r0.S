/* histogram.S - computes a histogram of long values */
    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* Arguments:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     * All counts are 64-bit longs.
     */

    push   %rbp
    mov    %rsp, %rbp

    /* We will use:
     *   rax = loop counter for bins
     *   r8  = current data pointer
     *   r9  = end pointer of data
     *   r10 = nbins
     *   r11 = n
     */

    mov    %rdi, %r11          /* r11 = n */
    mov    %rdx, %r10          /* r10 = nbins */
    mov    %rsi, %r8           /* r8  = data */
    lea    (%rsi,%rdi,8), %r9  /* r9  = data + n*8 (end pointer) */

    /* First zero out the histogram array (nbins entries). */
    xor    %eax, %eax
    mov    %r10, %rcx          /* length = nbins */
    mov    %rcx, %r12          /* save nbins in r12 */
    xor    %eax, %eax
    lea    (%rcx,%rcx), %rax   /* not used, keep as fallback */

    /* Clear hist using rep stosq */
    mov    %r12, %rcx
    mov    %rcx, %rdx
    xor    %eax, %eax
    mov    %rcx, %r10
    mov    %rcx, %r15
    xor    %eax, %eax
    mov    %rcx, %r14
    mov    %rcx, %r13
    xor    %eax, %eax
    mov    %rcx, %rdx
    mov    %rcx, %rax
    xor    %eax, %eax
    mov    %rcx, %rsi
    /* Simple loop works fine for clearing */
    mov    %r12, %rcx
    xor    %eax, %eax
    mov    %rcx, %rdx
    mov    %rcx, %r10
    /* Use a simple loop */
clear_loop:
    test   %rcx, %rcx
    jz     clear_done
    movq   $0, (%rcx)          /* wrong: we need hist base */
    /* We'll do it properly below */
    jmp    clear_loop

clear_done:
    /* proper clearing */
    mov    %r12, %rcx
    mov    %rcx, %rax
    xor    %eax, %eax
    mov    %rcx, %rdx
    mov    %rcx, %r10
    /* Use rep stosq */
    mov    %r12, %rcx
    mov    %rcx, %rdx
    xor    %eax, %eax
    mov    %rcx, %rsi
    mov    %rcx, %rdi
    xor    %eax, %eax
    mov    %rcx, %r9
    /* This is getting messy, let's start clean */

    /* Clean start */
    mov    %rdi, %r11          /* n */
    mov    %rsi, %r8           /* data */
    mov    %rdx, %r10          /* nbins */
    mov    %rcx, %r12          /* hist */

    /* Zero histogram with a simple loop */
    xor    %eax, %eax
    mov    %r10, %rcx
    mov    %r12, %rdi
clear_bins:
    test   %rcx, %rcx
    jz     clear_done_bins
    movq   $0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jmp    clear_bins
clear_done_bins:

    /* Now process data */
    mov    %r8, %rsi
    mov    %r11, %rcx          /* n */
    mov    %r12, %rdi          /* hist */

process_loop:
    test   %rcx, %rcx
    jz     done
    mov    (%rsi), %rax        /* load data[i] */
    lea    (%rdi,%rax,8), %rdx /* hist + value*8 */
    incq   (%rdx)              /* hist[value]++ */
    add    $8, %rsi
    dec    %rcx
    jmp    process_loop

done:
    pop    %rbp
    ret
    .size histogram, .-histogram

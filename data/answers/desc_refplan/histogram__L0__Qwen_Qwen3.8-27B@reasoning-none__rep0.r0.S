/* call-id: 123842 */
    .file   "histogram.s"
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Save registers we will clobber that are caller-saved? 
       Actually, all registers we plan to use are caller-saved (rax, r8, rsi, rdx, rcx, rdi).
       But we need to preserve the values of data, nbins, hist across loops.
       Let's reorganize:
       - We need: n (rdi), data (rsi), nbins (rdx), hist (rcx)
       - Loop 1: clear hist[0..nbins-1]
       - Loop 2: for i in 0..n-1, hist[data[i]]++
       
       Let's use:
       - rdi: n (unchanged in loop 1, but we might clobber it; let's save it or use differently)
       - Actually, let me be careful with register allocation.
       
       Plan:
       - Save original args:
         - rdi = n
         - rsi = data
         - rdx = nbins
         - rcx = hist
       
       Loop 1: zero hist[0..nbins-1]
         - Use rax as counter (0 to nbins-1)
         - Base pointer for hist: we can use rcx as base
         - Compare rax with rdx (nbins)
         
       Loop 2: for i = 0 to n-1:
         - rax = i (0 to n-1)
         - Load data[i] into r8
         - hist[r8]++ -> incq (rcx + r8*8)
       
       We need to preserve n and data and nbins between loops.
       n is in rdi, data in rsi, nbins in rdx, hist in rcx.
       
       In loop 1, we'll clobber rax. That's fine.
       After loop 1, we still have rdi, rsi, rdx, rcx intact.
       
       In loop 2, we'll clobber rax and r8. rdi (n), rsi (data), rcx (hist) are needed.
       rdx (nbins) is not needed in loop 2.
       
       Let me write this out.
    */

    /* Loop 1: zero hist[0..nbins-1] */
    xorl    %eax, %eax          /* rax = 0, bin index */
    testq   %rdx, %rdx          /* if nbins == 0, skip (but spec says nbins >= 1) */
    jle     .Lskip_zero
.Lzero_loop:
    movq    $0, (%rcx,%rax,8)   /* hist[rax] = 0 */
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_loop
.Lskip_zero:

    /* Loop 2: for i = 0; i < n; i++: hist[data[i]]++ */
    xorl    %eax, %eax          /* rax = 0, index into data */
    testq   %rdi, %rdi          /* if n == 0, skip (but spec says n >= 1) */
    jle     .Lend

.Lcount_loop:
    movq    (%rsi,%rax,8), %r8  /* r8 = data[rax] */
    incq    (%rcx,%r8,8)        /* hist[r8]++ */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop

.Lend:
    ret

    .size histogram, .-histogram
    .ident  "GCC: (Debian) 12.2.0"

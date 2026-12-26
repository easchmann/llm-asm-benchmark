    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* --- Step 1: zero out hist[0 .. nbins-1] --- */
    xorl    %eax, %eax              /* b = 0 */
.Lclear:
    cmpq    %rdx, %rax              /* b < nbins ? */
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
    incq    %rax
    jmp     .Lclear
.Lclear_done:

    /* --- Step 2: hist[data[i]]++ for i = 0 .. n-1 --- */
    xorl    %eax, %eax              /* i = 0 */
.Lcount:
    cmpq    %rdi, %rax              /* i < n ? */
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8      /* r8 = data[i]  (0 <= r8 <= nbins-1) */
    incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
    incq    %rax
    jmp     .Lcount

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits

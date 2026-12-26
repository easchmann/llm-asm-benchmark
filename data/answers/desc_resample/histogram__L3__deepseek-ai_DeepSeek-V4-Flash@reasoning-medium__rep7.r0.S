/* histogram.S - count occurrences of each value in data */
.text
.globl histogram
.type histogram, @function

histogram:
    /* Save arguments in safe registers */
    movq %rdi, %r8       /* r8 = n */
    movq %rsi, %r9       /* r9 = data pointer */
    movq %rdx, %r10      /* r10 = nbins */
    movq %rcx, %r11      /* r11 = hist pointer */

    /* Zero out the hist array */
    movq %r11, %rdi      /* rdi = hist */
    movq %r10, %rcx      /* rcx = nbins */
    xorl %eax, %eax
    rep stosq            /* store 0 for nbins qwords */

    /* Loop over all data elements */
    movq %r9, %rsi       /* rsi = data pointer */
    movq %r8, %rcx       /* rcx = n */
.Lloop:
    testq %rcx, %rcx
    jz .Ldone
    movq (%rsi), %rax    /* rax = data[i] */
    incq (%r11,%rax,8)   /* hist[data[i]]++ */
    addq $8, %rsi
    decq %rcx
    jmp .Lloop
.Ldone:
    ret

.size histogram, .-histogram

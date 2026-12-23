    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* Arguments:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     */

    /* Save callee-saved registers we will use */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Set up registers:
     *   r8  = n
     *   r9  = data
     *   r10 = nbins
     *   r11 = hist
     */
    mov    %rdi, %r8
    mov    %rsi, %r9
    mov    %rdx, %r10
    mov    %rcx, %r11

    /* Zero out the histogram array */
    xor    %eax, %eax
    mov    %r10, %rcx          /* length = nbins */
    mov    %r11, %rdi          /* destination = hist */
    rep stosq

    /* Process data */
    mov    %r9, %rsi           /* data pointer */
    mov    %r8, %rcx           /* n */
    mov    %r11, %rdi          /* hist base */

    test   %rcx, %rcx
    jz     .Ldone

.Lprocess_loop:
    mov    (%rsi), %rax        /* load data[i] */
    lea    (%rdi,%rax,8), %rdx /* hist + value*8 */
    incq   (%rdx)              /* hist[value]++ */
    add    $8, %rsi
    dec    %rcx
    jnz    .Lprocess_loop

.Ldone:
    /* Restore callee-saved registers */
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size histogram, .-histogram

/* histogram.S - scalar implementation */
    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* System V: rdi=n, rsi=data, rdx=nbins, rcx=hist */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* Save arguments in callee-saved registers */
    mov     %rdi, %r10          /* r10 = n */
    mov     %rsi, %r11          /* r11 = data */
    mov     %rdx, %r12          /* r12 = nbins */
    mov     %rcx, %r13          /* r13 = hist */

    /* Zero out histogram: for i in 0..nbins-1: hist[i]=0 */
    xor     %eax, %eax
    mov     %r12, %rcx
    mov     %r13, %rdi
    rep stosq

    /* Loop over all elements */
    xor     %r14, %r14          /* index into data */
    test    %r10, %r10
    jz      .Ldone

.Lloop:
    mov     (%r11,%r14,8), %rbx
    incq    (%r13,%rbx,8)
    inc     %r14
    cmp     %r10, %r14
    jl      .Lloop

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits

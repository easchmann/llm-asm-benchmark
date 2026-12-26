    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Save the histogram base and prepare to clear nbins bins. */
    movq    %rcx, %r8
    movq    %rdx, %rax
    pxor    %xmm0, %xmm0

    /* Clear two 64-bit bins per iteration. */
    cmpq    $2, %rax
    jb      .Lclear_tail
.Lclear_loop:
    movdqu  %xmm0, (%rcx)
    addq    $16, %rcx
    subq    $2, %rax
    cmpq    $2, %rax
    jae     .Lclear_loop

.Lclear_tail:
    /* A nonzero remainder here is exactly one bin. */
    testq   %rax, %rax
    je      .Lclear_done
    movq    $0, (%rcx)

.Lclear_done:
    /* Count each data element with a scalar read-modify-write. */
    testq   %rdi, %rdi
    je      .Ldone
.Lcount_loop:
    movq    (%rsi), %rax
    incq    (%r8,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lcount_loop

.Ldone:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits

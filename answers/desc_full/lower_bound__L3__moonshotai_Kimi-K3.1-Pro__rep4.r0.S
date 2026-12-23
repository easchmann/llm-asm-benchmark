        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx

        /* End pointer for keys; r8 advances through idx. */
        leaq    (%rcx,%rdx,8), %rdx

        /*
         * rbx = largest power of two not exceeding n.
         * This value is shared by all the searches.
         */
        bsrq    %rdi, %rax
        movq    %rcx, %r11
        movl    %eax, %ecx
        movl    $1, %ebx
        shlq    %cl, %rbx
        movq    %r11, %rcx

        .p2align 4
.Lquery_loop:
        movq    (%rcx), %r10          /* key */
        xorl    %eax, %eax            /* base = 0 */
        movq    %rbx, %r9             /* step */

        /*
         * Branchless binary lifting.  base is the number of initial
         * elements known to be smaller than key.  A block is included
         * precisely when its last element is smaller than key.
         */
        .p2align 4
.Lstep_loop:
        leaq    (%rax,%r9), %r11      /* candidate = base + step */
        cmpq    %rdi, %r11
        ja      .Lskip_step           /* candidate > n */

        cmpq    %r10, -8(%rsi,%r11,8) /* sorted[candidate-1] vs. key */
        cmovl   %r11, %rax            /* advance if element < key */

.Lskip_step:
        shrq    $1, %r9
        jnz     .Lstep_loop

        movq    %rax, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        cmpq    %rdx, %rcx
        jne     .Lquery_loop

        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits

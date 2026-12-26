/* lower_bound.S - x86-64 implementation of lower_bound using binary search */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Save callee-saved registers we will use */
    pushq   %r12
    pushq   %r13

    /* Parameters:
       rdi = n
       rsi = sorted
       rdx = q
       rcx = keys
       r8  = idx
    */
    movq    %rdi, %r9           /* r9 = n (constant) */

    testq   %rdx, %rdx          /* if q == 0, nothing to do */
    jz      1f

2:  /* Outer loop over keys */
    movq    (%rcx), %rdi        /* load current key into rdi */
    addq    $8, %rcx            /* advance keys pointer */

    xorq    %r10, %r10          /* low = 0 */
    movq    %r9, %r11           /* high = n */

3:  /* Inner binary search loop */
    cmpq    %r10, %r11
    jge     4f                  /* exit if low >= high */

    movq    %r10, %rax
    addq    %r11, %rax
    shrq    $1, %rax            /* mid = (low + high) / 2 */

    movq    (%rsi,%rax,8), %r12 /* val = sorted[mid] */
    cmpq    %rdi, %r12          /* compare val - key (signed) */
    leaq    1(%rax), %r13       /* mid + 1 */

    /* if val < key: low = mid + 1, else high = mid */
    cmovl   %r13, %r10
    cmovge  %rax, %r11

    jmp     3b

4:  /* Store result */
    movq    %r10, (%r8)         /* idx[i] = low */
    addq    $8, %r8             /* advance idx pointer */

    decq    %rdx                /* decrement key count */
    jnz     2b                  /* repeat for next key */

1:  /* Restore callee-saved registers and return */
    popq    %r13
    popq    %r12
    ret

.size lower_bound, .-lower_bound

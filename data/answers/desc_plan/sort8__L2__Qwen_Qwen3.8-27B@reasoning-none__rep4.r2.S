    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

sort8:
    /* void sort8(long n, long *a)
       n = rdi, a = rsi
       n is a positive multiple of 8
       Sort each block of 8 64-bit integers in place */
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r12
    shrq    $3, %r12            /* r12 = n/8 = number of blocks */
    testq   %r12, %r12
    jz      .sort8_done

    movq    %rsi, %rbx          /* rbx = pointer to current block */

.sort8_loop:
    /* Load 8 64-bit integers into registers */
    movq    (%rbx),      %r13   /* e0 */
    movq    8(%rbx),     %r14   /* e1 */
    movq    16(%rbx),    %r15   /* e2 */
    movq    24(%rbx),    %r10   /* e3 */
    movq    32(%rbx),    %rax   /* e4 */
    movq    40(%rbx),    %rcx   /* e5 */
    movq    48(%rbx),    %r11   /* e6 */
    movq    56(%rbx),    %r8    /* e7 */

    /* Sorting network for 8 elements using compare-exchange:
       (i,j) means ensure value at position i <= value at position j */
    
    /* Step 1: (0,1) (2,3) (4,5) (6,7) */
    cmpq    %r14, %r13
    cmovg   %r14, %r13    /* if e1 > e0, then e0 = e1 (but we want min, so swap logic) */
    /* Wait, the standard approach is:
       if a > b, swap. Let me redo with explicit swaps. */
    
    /* Let me restart the sort with a clean implementation */
    movq    (%rbx),      %r13   /* e0 */
    movq    8(%rbx),     %r14   /* e1 */
    movq    16(%rbx),    %r15   /* e2 */
    movq    24(%rbx),    %r10   /* e3 */
    movq    32(%rbx),    %rax   /* e4 */
    movq    40(%rbx),    %rcx   /* e5 */
    movq    48(%rbx),    %r11   /* e6 */
    movq    56(%rbx),    %r8    /* e7 */

    /* Compare-exchange helper: if left > right, swap */
    /* (0,1): r13, r14 */
    cmpq    %r13, %r14
    jg      .swap_01
    jmp     .after_01
.swap_01:
    xchgq   %r13, %r14
.after_01:
    /* (2,3): r15, r10 */
    cmpq    %r15, %r10
    jg      .swap_23
    jmp     .after_23
.swap_23:
    xchgq   %r15, %r10
.after_23:
    /* (4,5): rax, rcx */
    cmpq    %rax, %rcx
    jg      .swap_45
    jmp     .after_45
.swap_45:
    xchgq   %rax, %rcx
.after_45:
    /* (6,7): r11, r8 */
    cmpq    %r11, %r8
    jg      .swap_67
    jmp     .after_67
.swap_67:
    xchgq   %r11, %r8
.after_67:

    /* Step 2: (0,2) (1,3) (4,6) (5,7) */
    /* (0,2): r13, r15 */
    cmpq    %r13, %r15
    jg      .swap_02
    jmp     .after_02
.swap_02:
    xchgq   %r13, %r15
.after_02:
    /* (1,3): r14, r10 */
    cmpq    %r14, %r10
    jg      .swap_13
    jmp     .after_13
.swap_13:
    xchgq   %r14, %r10
.after_13:
    /* (4,6): rax, r11 */
    cmpq    %rax, %r11
    jg      .swap_46
    jmp     .after_46
.swap_46:
    xchgq   %rax, %r11
.after_46:
    /* (5,7): rcx, r8 */
    cmpq    %rcx, %r8
    jg      .swap_57
    jmp     .after_57
.swap_57:
    xchgq   %rcx, %r8
.after_57:

    /* Step 3: (1,2) (5,6) */
    /* (1,2): r14, r15 */
    cmpq    %r14, %r15
    jg      .swap_12a
    jmp     .after_12a
.swap_12a:
    xchgq   %r14, %r15
.after_12a:
    /* (5,6): rcx, r11 */
    cmpq    %rcx, %r11
    jg      .swap_56a
    jmp     .after_56a
.swap_56a:
    xchgq   %rcx, %r11
.after_56a:

    /* Step 4: (0,4) (1,5) (2,6) (3,7) */
    /* (0,4): r13, rax */
    cmpq    %r13, %rax
    jg      .swap_04
    jmp     .after_04
.swap_04:
    xchgq   %r13, %rax
.after_04:
    /* (1,5): r14, rcx */
    cmpq    %r14, %rcx
    jg      .swap_15
    jmp     .after_15
.swap_15:
    xchgq   %r14, %rcx
.after_15:
    /* (2,6): r15, r11 */
    cmpq    %r15, %r11
    jg      .swap_26
    jmp     .after_26
.swap_26:
    xchgq   %r15, %r11
.after_26:
    /* (3,7): r10, r8 */
    cmpq    %r10, %r8
    jg      .swap_37
    jmp     .after_37
.swap_37:
    xchgq   %r10, %r8
.after_37:

    /* Step 5: (1,4) (2,5) (3,6) */
    /* (1,4): r14, rax */
    cmpq    %r14, %rax
    jg      .swap_14
    jmp     .after_14
.swap_14:
    xchgq   %r14, %rax
.after_14:
    /* (2,5): r15, rcx */
    cmpq    %r15, %rcx
    jg      .swap_25
    jmp     .after_25
.swap_25:
    xchgq   %r15, %rcx
.after_25:
    /* (3,6): r10, r11 */
    cmpq    %r10, %r11
    jg      .swap_36
    jmp     .after_36
.swap_36:
    xchgq   %r10, %r11
.after_36:

    /* Step 6: (1,2) (3,4) */
    /* (1,2): r14, r15 */
    cmpq    %r14, %r15
    jg      .swap_12b
    jmp     .after_12b
.swap_12b:
    xchgq   %r14, %r15
.after_12b:
    /* (3,4): r10, rax */
    cmpq    %r10, %rax
    jg      .swap_34
    jmp     .after_34
.swap_34:
    xchgq   %r10, %rax
.after_34:

    /* Step 7: (2,3) */
    /* (2,3): r15, r10 */
    cmpq    %r15, %r10
    jg      .swap_23b
    jmp     .after_23b
.swap_23b:
    xchgq   %r15, %r10
.after_23b:

    /* Store results back */
    movq    %r13, (%rbx)
    movq    %r14, 8(%rbx)
    movq    %r15, 16(%rbx)
    movq    %r10, 24(%rbx)
    movq    %rax, 32(%rbx)
    movq    %rcx, 40(%rbx)
    movq    %r11, 48(%rbx)
    movq    %r8,  56(%rbx)

    addq    $64, %rbx
    decq    %r12
    jnz     .sort8_loop

.sort8_done:
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, .-sort8

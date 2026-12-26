.section .text
.globl sort8
.type sort8, @function
sort8:
    /* rdi = n (number of elements), rsi = a (pointer to array) */
    /* n is a positive multiple of 8. */
    /* Convert n to group count (n / 8) */
    shrq    $3, %rdi            /* rdi = number of groups */
    testq   %rdi, %rdi
    jz      .Ldone              /* no groups (should not happen per spec, but safe) */

.Lgroup_loop:
    /* rsi points to the start of the current group of 8 longs */
    /* Insertion sort on 8 elements: indices 0..7 */
    movq    $1, %rcx            /* outer loop index i = 1 */

.Louter_loop:
    /* Load key = a[i] */
    movq    (%rsi, %rcx, 8), %rax
    /* j = i - 1 */
    leaq    -1(%rcx), %rdx

.Linner_loop:
    /* while j >= 0 */
    testq   %rdx, %rdx
    js      .Linsert            /* j < 0, exit inner loop */

    /* if a[j] <= key (signed), break */
    cmpq    %rax, (%rsi, %rdx, 8)
    jle     .Linsert            /* signed comparison: mem <= reg */

    /* a[j+1] = a[j] */
    movq    (%rsi, %rdx, 8), %r8
    movq    %r8, 8(%rsi, %rdx, 8)

    /* j-- */
    decq    %rdx
    jmp     .Linner_loop

.Linsert:
    /* a[j+1] = key */
    movq    %rax, 8(%rsi, %rdx, 8)

    /* Next i */
    incq    %rcx
    cmpq    $8, %rcx
    jne     .Louter_loop        /* loop while i < 8 (i = 1..7) */

    /* Advance to next group (8 * 8 bytes = 64) */
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8

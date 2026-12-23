.text
.globl sort8
.type sort8, @function
sort8:
    /* 
     * void sort8(long n, long *a)
     * rdi = n (multiple of 8)
     * rsi = a
     * Sort each consecutive group of 8 elements in place.
     * Uses a Batcher's odd-even merge sorting network (19 comparators)
     * with conditional moves. Callee-saved registers r12-r15 are preserved.
     */
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rcx        # n
    shr     $3, %rcx          # n/8 groups
    test    %rcx, %rcx
    jz      .Lend

.Lloop:
    /* Load 8 elements from memory into registers r8-r15 */
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    /* Comparator macro using %rax as temporary.
     * Each comparator: cmp a,b; if a>b swap(a,b) via cmovg.
     */

    /* Stage 1: (0,1) (2,3) (4,5) (6,7) */
    cmp     %r9, %r8
    cmovg   %r8, %rax
    cmovg   %r9, %r8
    cmovg   %rax, %r9

    cmp     %r11, %r10
    cmovg   %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    cmp     %r13, %r12
    cmovg   %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    cmp     %r15, %r14
    cmovg   %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    /* Stage 2: (0,2) (1,3) (4,6) (5,7) */
    cmp     %r10, %r8
    cmovg   %r8, %rax
    cmovg   %r10, %r8
    cmovg   %rax, %r10

    cmp     %r11, %r9
    cmovg   %r9, %rax
    cmovg   %r11, %r9
    cmovg   %rax, %r11

    cmp     %r14, %r12
    cmovg   %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    cmp     %r15, %r13
    cmovg   %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    /* Stage 3: (1,2) (5,6) */
    cmp     %r10, %r9
    cmovg   %r9, %rax
    cmovg   %r10, %r9
    cmovg   %rax, %r10

    cmp     %r14, %r13
    cmovg   %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    /* Stage 4: (0,4) (1,5) (2,6) (3,7) */
    cmp     %r12, %r8
    cmovg   %r8, %rax
    cmovg   %r12, %r8
    cmovg   %rax, %r12

    cmp     %r13, %r9
    cmovg   %r9, %rax
    cmovg   %r13, %r9
    cmovg   %rax, %r13

    cmp     %r14, %r10
    cmovg   %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    cmp     %r15, %r11
    cmovg   %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    /* Stage 5: (2,4) (3,5) */
    cmp     %r12, %r10
    cmovg   %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    cmp     %r13, %r11
    cmovg   %r11, %rax
    cmovg   %r13, %r11
    cmovg   %rax, %r13

    /* Stage 6: (1,2) (3,4) (5,6) */
    cmp     %r10, %r9
    cmovg   %r9, %rax
    cmovg   %r10, %r9
    cmovg   %rax, %r10

    cmp     %r12, %r11
    cmovg   %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    cmp     %r14, %r13
    cmovg   %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    /* Stage 7: (2,3) (4,5) */
    cmp     %r11, %r10
    cmovg   %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    cmp     %r13, %r12
    cmovg   %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    /* Stage 8: (3,4) */
    cmp     %r12, %r11
    cmovg   %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    /* Store sorted 8 elements back to memory */
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    add     $64, %rsi         # advance to next group (8 * 8 bytes)
    dec     %rcx
    jnz     .Lloop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
.size sort8, .-sort8

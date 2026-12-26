.text
.globl sort8
.type sort8, @function

sort8:
    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %r12

    /* rdi = n (number of elements), rsi = a (pointer) */
    /* Use rdi as loop counter (decrement by 8 each iteration) */
    testq   %rdi, %rdi
    jz      .Lend

.Lloop:
    /* Load 8 elements into registers:
     * v[0] -> %rax, v[1] -> %rbx, v[2] -> %rcx, v[3] -> %rdx,
     * v[4] -> %r8,  v[5] -> %r9,  v[6] -> %r10, v[7] -> %r11
     */
    movq    (%rsi), %rax
    movq    8(%rsi), %rbx
    movq    16(%rsi), %rcx
    movq    24(%rsi), %rdx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    /* Comparator 0: (0,1) -> %rax, %rbx */
    movq    %rax, %r12
    cmpq    %rbx, %rax
    cmovg   %rbx, %rax
    cmovg   %r12, %rbx

    /* Comparator 1: (2,3) -> %rcx, %rdx */
    movq    %rcx, %r12
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx

    /* Comparator 2: (4,5) -> %r8, %r9 */
    movq    %r8, %r12
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    /* Comparator 3: (6,7) -> %r10, %r11 */
    movq    %r10, %r12
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %r12, %r11

    /* Comparator 4: (0,2) -> %rax, %rcx */
    movq    %rax, %r12
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx

    /* Comparator 5: (1,3) -> %rbx, %rdx */
    movq    %rbx, %r12
    cmpq    %rdx, %rbx
    cmovg   %rdx, %rbx
    cmovg   %r12, %rdx

    /* Comparator 6: (4,6) -> %r8, %r10 */
    movq    %r8, %r12
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %r12, %r10

    /* Comparator 7: (5,7) -> %r9, %r11 */
    movq    %r9, %r12
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %r12, %r11

    /* Comparator 8: (1,2) -> %rbx, %rcx */
    movq    %rbx, %r12
    cmpq    %rcx, %rbx
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx

    /* Comparator 9: (5,6) -> %r9, %r10 */
    movq    %r9, %r12
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    /* Comparator 10: (0,4) -> %rax, %r8 */
    movq    %rax, %r12
    cmpq    %r8, %rax
    cmovg   %r8, %rax
    cmovg   %r12, %r8

    /* Comparator 11: (3,7) -> %rdx, %r11 */
    movq    %rdx, %r12
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %r12, %r11

    /* Comparator 12: (1,5) -> %rbx, %r9 */
    movq    %rbx, %r12
    cmpq    %r9, %rbx
    cmovg   %r9, %rbx
    cmovg   %r12, %r9

    /* Comparator 13: (2,6) -> %rcx, %r10 */
    movq    %rcx, %r12
    cmpq    %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %r12, %r10

    /* Comparator 14: (1,4) -> %rbx, %r8 */
    movq    %rbx, %r12
    cmpq    %r8, %rbx
    cmovg   %r8, %rbx
    cmovg   %r12, %r8

    /* Comparator 15: (3,6) -> %rdx, %r10 */
    movq    %rdx, %r12
    cmpq    %r10, %rdx
    cmovg   %r10, %rdx
    cmovg   %r12, %r10

    /* Comparator 16: (2,4) -> %rcx, %r8 */
    movq    %rcx, %r12
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %r12, %r8

    /* Comparator 17: (3,5) -> %rdx, %r9 */
    movq    %rdx, %r12
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %r12, %r9

    /* Comparator 18: (3,4) -> %rdx, %r8 */
    movq    %rdx, %r12
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %r12, %r8

    /* Store sorted elements back */
    movq    %rax, (%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    /* Advance to next chunk of 8 elements (64 bytes) */
    addq    $64, %rsi
    subq    $8, %rdi
    jnz     .Lloop

.Lend:
    /* Restore callee-saved registers */
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8

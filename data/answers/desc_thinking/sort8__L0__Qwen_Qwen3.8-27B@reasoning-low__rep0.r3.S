    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rdi, %rbx
    shrq    $3, %rbx              # rbx = n/8 (number of blocks)
    xorl    %eax, %eax            # rax = 0 (byte offset)
.Lloop:
    movq    0(%rsi,%rax),    %rcx
    movq    8(%rsi,%rax),    %rdx
    movq    16(%rsi,%rax),   %r8
    movq    24(%rsi,%rax),   %r9
    movq    32(%rsi,%rax),   %r10
    movq    40(%rsi,%rax),   %r11
    movq    48(%rsi,%rax),   %r12
    movq    56(%rsi,%rax),   %r13

    /* CE(0,1): rcx, rdx */
    cmpq    %rdx, %rcx
    movq    %rcx, %r14
    cmovgq  %rdx, %rcx
    cmovgq  %r14, %rdx

    /* CE(2,3): r8, r9 */
    cmpq    %r9, %r8
    movq    %r8, %r14
    cmovgq  %r9, %r8
    cmovgq  %r14, %r9

    /* CE(4,5): r10, r11 */
    cmpq    %r11, %r10
    movq    %r10, %r14
    cmovgq  %r11, %r10
    cmovgq  %r14, %r11

    /* CE(6,7): r12, r13 */
    cmpq    %r13, %r12
    movq    %r12, %r14
    cmovgq  %r13, %r12
    cmovgq  %r14, %r13

    /* CE(0,2): rcx, r8 */
    cmpq    %r8, %rcx
    movq    %rcx, %r14
    cmovgq  %r8, %rcx
    cmovgq  %r14, %r8

    /* CE(1,3): rdx, r9 */
    cmpq    %r9, %rdx
    movq    %rdx, %r14
    cmovgq  %r9, %rdx
    cmovgq  %r14, %r9

    /* CE(4,6): r10, r12 */
    cmpq    %r12, %r10
    movq    %r10, %r14
    cmovgq  %r12, %r10
    cmovgq  %r14, %r12

    /* CE(5,7): r11, r13 */
    cmpq    %r13, %r11
    movq    %r11, %r14
    cmovgq  %r13, %r11
    cmovgq  %r14, %r13

    /* CE(1,2): rdx, r8 */
    cmpq    %r8, %rdx
    movq    %rdx, %r14
    cmovgq  %r8, %rdx
    cmovgq  %r14, %r8

    /* CE(5,6): r11, r12 */
    cmpq    %r12, %r11
    movq    %r11, %r14
    cmovgq  %r12, %r11
    cmovgq  %r14, %r12

    /* CE(0,4): rcx, r10 */
    cmpq    %r10, %rcx
    movq    %rcx, %r14
    cmovgq  %r10, %rcx
    cmovgq  %r14, %r10

    /* CE(3,7): r9, r13 */
    cmpq    %r13, %r9
    movq    %r9, %r14
    cmovgq  %r13, %r9
    cmovgq  %r14, %r13

    /* CE(1,5): rdx, r11 */
    cmpq    %r11, %rdx
    movq    %rdx, %r14
    cmovgq  %r11, %rdx
    cmovgq  %r14, %r11

    /* CE(2,6): r8, r12 */
    cmpq    %r12, %r8
    movq    %r8, %r14
    cmovgq  %r12, %r8
    cmovgq  %r14, %r12

    /* CE(1,4): rdx, r10 */
    cmpq    %r10, %rdx
    movq    %rdx, %r14
    cmovgq  %r10, %rdx
    cmovgq  %r14, %r10

    /* CE(3,6): r9, r12 */
    cmpq    %r12, %r9
    movq    %r9, %r14
    cmovgq  %r12, %r9
    cmovgq  %r14, %r12

    /* CE(2,4): r8, r10 */
    cmpq    %r10, %r8
    movq    %r8, %r14
    cmovgq  %r10, %r8
    cmovgq  %r14, %r10

    /* CE(3,5): r9, r11 */
    cmpq    %r11, %r9
    movq    %r9, %r14
    cmovgq  %r11, %r9
    cmovgq  %r14, %r11

    /* CE(3,4): r9, r10 */
    cmpq    %r10, %r9
    movq    %r9, %r14
    cmovgq  %r10, %r9
    cmovgq  %r14, %r10

    movq    %rcx,  0(%rsi,%rax)
    movq    %rdx,  8(%rsi,%rax)
    movq    %r8,   16(%rsi,%rax)
    movq    %r9,   24(%rsi,%rax)
    movq    %r10,  32(%rsi,%rax)
    movq    %r11,  40(%rsi,%rax)
    movq    %r12,  48(%rsi,%rax)
    movq    %r13,  56(%rsi,%rax)

    addq    $64, %rax
    decq    %rbx
    jnz     .Lloop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8

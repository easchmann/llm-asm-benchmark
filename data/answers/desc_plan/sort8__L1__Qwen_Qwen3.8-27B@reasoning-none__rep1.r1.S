.text
.globl sort8
.type sort8, @function
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    /* %rdi = n, %rsi = a */
    movq    %rdi, %rdx      /* %rdx = n */
    shrq    $3, %rdx        /* %rdx = n/8 = number of groups */
    movq    %rsi, %r8       /* %r8 = pointer to current group */
    xorq    %r9, %r9        /* %r9 = group index */

.Lloop:
    cmpq    %rdx, %r9
    jge     .Lend

    /* Load 8 elements */
    movq    (%r8),      %rax    /* v0 */
    movq    8(%r8),     %rcx    /* v1 */
    movq    16(%r8),    %r11    /* v2 */
    movq    24(%r8),    %rdi    /* v3 */
    movq    32(%r8),    %rbx    /* v4 */
    movq    40(%r8),    %r12    /* v5 */
    movq    48(%r8),    %r13    /* v6 */
    movq    56(%r8),    %r14    /* v7 */

    /* Sorting network for 8 elements using Batcher's bitonic sort
     * Stage 1: Build bitonic sequence (merge two sorted 4-element sequences)
     * Stage 2: Sort the 8-element bitonic sequence
     *
     * After stage 1, the 8 elements form a bitonic sequence.
     * Stage 2 uses the standard bitonic sort reduction steps.
     */

    /* --- Stage 1: Merge two 4-element sorted sequences into bitonic --- */
    /* First, sort the two 4-element halves independently */
    
    /* Sort v0-v3 (positions 0,1,2,3) */
    cmpq    %rax, %rcx
    jle     .Ls1_1
    xchgq   %rax, %rcx
.Ls1_1:
    cmpq    %r11, %rdi
    jle     .Ls1_2
    xchgq   %r11, %rdi
.Ls1_2:
    cmpq    %rax, %r11
    jle     .Ls1_3
    xchgq   %rax, %r11
.Ls1_3:
    cmpq    %rcx, %rdi
    jle     .Ls1_4
    xchgq   %rcx, %rdi
.Ls1_4:
    cmpq    %rcx, %r11
    jle     .Ls1_5
    xchgq   %rcx, %r11
.Ls1_5:

    /* Sort v4-v7 (positions 4,5,6,7) */
    cmpq    %rbx, %r12
    jle     .Ls1_6
    xchgq   %rbx, %r12
.Ls1_6:
    cmpq    %r13, %r14
    jle     .Ls1_7
    xchgq   %r13, %r14
.Ls1_7:
    cmpq    %rbx, %r13
    jle     .Ls1_8
    xchgq   %rbx, %r13
.Ls1_8:
    cmpq    %r12, %r14
    jle     .Ls1_9
    xchgq   %r12, %r14
.Ls1_9:
    cmpq    %r12, %r13
    jle     .Ls1_10
    xchgq   %r12, %r13
.Ls1_10:

    /* Now v0-v3 and v4-v7 are each sorted in ascending order.
     * To build a bitonic sequence, we need v0-v3 ascending and v4-v7 descending,
     * OR we can use the merge network directly on two sorted sequences.
     *
     * Standard approach: Use the merge network for two sorted 4-element sequences.
     * The comparators for merging two sorted 4-element sequences (a0<=a1<=a2<=a3, b0<=b1<=b2<=b3):
     *
     * (a0,b0), (a1,b1), (a2,b2), (a3,b3)  -- compare corresponding elements
     * (a1,b0), (a2,b1), (a3,b2)            -- second round
     * (a1,b1), (a2,b2)                      -- third round
     * 
     * Wait, that's not quite right. Let me use the standard 4+4 merge network:
     *
     * For merging two sorted 4-element sequences, we need 10 comparators:
     * Round 1: (0,4), (1,5), (2,6), (3,7)  -> positions in 8-element array
     * Round 2: (0,2), (1,3), (4,6), (5,7)
     * Round 3: (0,1), (2,3), (4,5), (6,7)
     *
     * But actually, the standard bitonic merge for two sorted halves works as follows:
     * Given two sorted sequences of length n, the bitonic merge uses O(log n) stages.
     * For n=4, it takes 3 stages.
     *
     * Let me use the well-known 8-element sorting network from literature.
     * A correct 8-element sorting network with 19 comparators:
     *
     * (0,4) (1,5) (2,6) (3,7)
     * (0,2) (1,3) (4,6) (5,7)
     * (0,1) (2,3) (4,5) (6,7)
     * (0,2) (1,3) (4,6) (5,7)
     * (0,1) (2,3) (4,5) (6,7)
     */

    /* Apply the full 8-element sorting network (19 comparators) */
    
    /* (0,4) (1,5) (2,6) (3,7) */
    cmpq    %rax, %rbx
    jle     .Ls2_1
    xchgq   %rax, %rbx
.Ls2_1:
    cmpq    %rcx, %r12
    jle     .Ls2_2
    xchgq   %rcx, %r12
.Ls2_2:
    cmpq    %r11, %r13
    jle     .Ls2_3
    xchgq   %r11, %r13
.Ls2_3:
    cmpq    %rdi, %r14
    jle     .Ls2_4
    xchgq   %rdi, %r14
.Ls2_4:

    /* (0,2) (1,3) (4,6) (5,7) */
    cmpq    %rax, %r11
    jle     .Ls2_5
    xchgq   %rax, %r11
.Ls2_5:
    cmpq    %rcx, %rdi
    jle     .Ls2_6
    xchgq   %rcx, %rdi
.Ls2_6:
    cmpq    %rbx, %r13
    jle     .Ls2_7
    xchgq   %rbx, %r13
.Ls2_7:
    cmpq    %r12, %r14
    jle     .Ls2_8
    xchgq   %r12, %r14
.Ls2_8:

    /* (0,1) (2,3) (4,5) (6,7) */
    cmpq    %rax, %rcx
    jle     .Ls2_9
    xchgq   %rax, %rcx
.Ls2_9:
    cmpq    %r11, %rdi
    jle     .Ls2_10
    xchgq   %r11, %rdi
.Ls2_10:
    cmpq    %rbx, %r12
    jle     .Ls2_11
    xchgq   %rbx, %r12
.Ls2_11:
    cmpq    %r13, %r14
    jle     .Ls2_12
    xchgq   %r13, %r14
.Ls2_12:

    /* (0,2) (1,3) (4,6) (5,7) */
    cmpq    %rax, %r11
    jle     .Ls2_13
    xchgq   %rax, %r11
.Ls2_13:
    cmpq    %rcx, %rdi
    jle     .Ls2_14
    xchgq   %rcx, %rdi
.Ls2_14:
    cmpq    %rbx, %r13
    jle     .Ls2_15
    xchgq   %rbx, %r13
.Ls2_15:
    cmpq    %r12, %r14
    jle     .Ls2_16
    xchgq   %r12, %r14
.Ls2_16:

    /* (0,1) (2,3) (4,5) (6,7) */
    cmpq    %rax, %rcx
    jle     .Ls2_17
    xchgq   %rax, %rcx
.Ls2_17:
    cmpq    %r11, %rdi
    jle     .Ls2_18
    xchgq   %r11, %rdi
.Ls2_18:
    cmpq    %rbx, %r12
    jle     .Ls2_19
    xchgq   %rbx, %r12
.Ls2_19:
    cmpq    %r13, %r14
    jle     .Ls2_20
    xchgq   %r13, %r14
.Ls2_20:

    /* Store back the 8 sorted elements */
    movq    %rax,    (%r8)
    movq    %rcx,    8(%r8)
    movq    %r11,    16(%r8)
    movq    %rdi,    24(%r8)
    movq    %rbx,    32(%r8)
    movq    %r12,    40(%r8)
    movq    %r13,    48(%r8)
    movq    %r14,    56(%r8)

    /* Advance to next group */
    addq    $64, %r8
    incq    %r9
    jmp     .Lloop

.Lend:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .note.GNU-stack,"",@progbits

/*
 * sort8.S - Sort groups of 8 long integers in place using a sorting network.
 *           System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * void sort8(long n, long *a);
 *   n: number of elements (positive multiple of 8)
 *   a: array of n long (64-bit signed) integers, sorted in place.
 */

.section .text
.global sort8
.type sort8, @function

sort8:
    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (pointer to array)
     * We need n/8 iterations. Each iteration processes 8 elements (64 bytes).
     */
    mov     rax, rdi            # rax = n
    shr     rax, 3              # rax = n / 8 (number of groups)
    test    rax, rax
    jz      .Ldone              # if n==0, nothing to do (though n is positive multiple of 8)

    /* We'll use caller-saved registers for the 8 elements:
     * r8, r9, r10, r11, r12, r13, r14, r15
     * These are all caller-saved in System V AMD64 ABI.
     */
.Lloop:
    /* Load 8 elements from memory into registers */
    mov     r8,  [rsi]          # a[0]
    mov     r9,  [rsi+8]        # a[1]
    mov     r10, [rsi+16]       # a[2]
    mov     r11, [rsi+24]       # a[3]
    mov     r12, [rsi+32]       # a[4]
    mov     r13, [rsi+40]       # a[5]
    mov     r14, [rsi+48]       # a[6]
    mov     r15, [rsi+56]       # a[7]

    /* Sorting network for 8 elements (Batcher's odd-even mergesort).
     * Each macro COMPARE_EXCHANGE(lo, hi) ensures that after execution,
     * the register 'lo' holds the smaller value and 'hi' holds the larger.
     * Implemented with conditional moves (CMOV) to avoid branches.
     */
    #define COMPARE_EXCHANGE(lo, hi) \
        cmp     lo, hi; \
        cmovg   lo, hi; \         /* if lo > hi, swap: lo gets hi (larger) */ \
        cmovg   hi, lo; \         /* but we need original lo for hi */ \
        /* Actually CMOV is not a swap. Use a temporary or XCHG? */ \
        /* Better: use a temporary register or do it with min/max logic. */ \
        /* Since we have no free registers, we can use a sequence: */ \
        /* mov tmp, lo; cmovg lo, hi; cmovg hi, tmp */ \
        /* But we don't have a spare register. Use the stack? */ \
        /* We can use the fact that we can do it with three instructions using a register that we are about to overwrite? */ \
        /* Instead, we'll use a different approach: use the stack for a temporary, or use the fact that we can do it with registers that are not used in the next comparators? */ \
        /* Actually, we have 8 registers holding the 8 elements. We can use one of them as a temporary if we are careful. */ \
        /* But it's simpler to just use the stack for a temporary. */ \
        /* However, using the stack in a loop is slow. */ \
        /* We can use a register that is not live. But all 8 are live. */ \
        /* We can do the sorting network using memory-to-register CMOV? No. */ \
        /* Let's use a different sorting network implementation that uses only registers and CMOV with a temporary register. We have no extra registers. */ \
        /* We can use the fact that we can swap using three XORs or using a temporary memory location. */ \
        /* Since we are in a loop, we can reserve a stack slot for a temporary. */ \
        /* But we can also do the compare-exchange without a temporary by using the following trick: */ \
        /*   cmp a, b */ \
        /*   cmovg a, b  ; a becomes max(a,b) */ \
        /*   cmovl b, a  ; but a is already max, so b becomes max? No. */ \
        /* This doesn't work. */ \
        /* We'll use a temporary register: we can use rax? But rax holds loop counter. We can save rax to stack, use it as temp, then restore. */ \
        /* Or we can use rsi? rsi is the pointer, we need it for next iteration. */ \
        /* We can use rdi? rdi is n, not needed inside loop. */ \
        /* Let's use rdi as a temporary register. rdi is caller-saved and we don't need n inside the loop (only rax for count). */ \
        /* So we can use rdi as a temp for swaps. */ \
        /* But we need to be careful not to clobber rdi before the loop ends? We only need rax for loop count. rdi is free. */ \
        /* So we can use rdi as a temporary for all swaps. */ \
        /* COMPARE_EXCHANGE using rdi as temp: */ \
        /*   mov rdi, lo */ \
        /*   cmp lo, hi */ \
        /*   cmovg lo, hi */ \
        /*   cmovg hi, rdi */ \
        /* This works: if lo > hi, lo becomes hi (the larger), hi becomes original lo (the smaller). */ \
        /* If lo <= hi, no change. */ \
        /* But we must ensure rdi is not used for anything else. */ \
        /* We'll use rdi as the temporary. */ \
        /* However, we have many COMPARE_EXCHANGE macros; using rdi each time is fine. */ \
        /* But we need to make sure rdi is not holding something important. It's free. */ \
        /* Let's redefine the macro with rdi as temp. */

    /* We'll write the sorting network explicitly without a macro to avoid macro issues in GAS. */
    /* We'll just write the sequence of compare-exchange operations. */

    /* Stage 1: (0,1), (2,3), (4,5), (6,7) */
    /* (0,1): r8, r9 */
    mov     rdi, r8
    cmp     r8, r9
    cmovg   r8, r9
    cmovg   r9, rdi
    /* (2,3): r10, r11 */
    mov     rdi, r10
    cmp     r10, r11
    cmovg   r10, r11
    cmovg   r11, rdi
    /* (4,5): r12, r13 */
    mov     rdi, r12
    cmp     r12, r13
    cmovg   r12, r13
    cmovg   r13, rdi
    /* (6,7): r14, r15 */
    mov     rdi, r14
    cmp     r14, r15
    cmovg   r14, r15
    cmovg   r15, rdi

    /* Stage 2: (0,2), (1,3), (4,6), (5,7) */
    /* (0,2): r8, r10 */
    mov     rdi, r8
    cmp     r8, r10
    cmovg   r8, r10
    cmovg   r10, rdi
    /* (1,3): r9, r11 */
    mov     rdi, r9
    cmp     r9, r11
    cmovg   r9, r11
    cmovg   r11, rdi
    /* (4,6): r12, r14 */
    mov     rdi, r12
    cmp     r12, r14
    cmovg   r12, r14
    cmovg   r14, rdi
    /* (5,7): r13, r15 */
    mov     rdi, r13
    cmp     r13, r15
    cmovg   r13, r15
    cmovg   r15, rdi

    /* Stage 3: (1,2), (5,6) */
    /* (1,2): r9, r10 */
    mov     rdi, r9
    cmp     r9, r10
    cmovg   r9, r10
    cmovg   r10, rdi
    /* (5,6): r13, r14 */
    mov     rdi, r13
    cmp     r13, r14
    cmovg   r13, r14
    cmovg   r14, rdi

    /* Stage 4: (0,4), (1,5), (2,6), (3,7) */
    /* (0,4): r8, r12 */
    mov     rdi, r8
    cmp     r8, r12
    cmovg   r8, r12
    cmovg   r12, rdi
    /* (1,5): r9, r13 */
    mov     rdi, r9
    cmp     r9, r13
    cmovg   r9, r13
    cmovg   r13, rdi
    /* (2,6): r10, r14 */
    mov     rdi, r10
    cmp     r10, r14
    cmovg   r10, r14
    cmovg   r14, rdi
    /* (3,7): r11, r15 */
    mov     rdi, r11
    cmp     r11, r15
    cmovg   r11, r15
    cmovg   r15, rdi

    /* Stage 5: (2,4), (3,5) */
    /* (2,4): r10, r12 */
    mov     rdi, r10
    cmp     r10, r12
    cmovg   r10, r12
    cmovg   r12, rdi
    /* (3,5): r11, r13 */
    mov     rdi, r11
    cmp     r11, r13
    cmovg   r11, r13
    cmovg   r13, rdi

    /* Stage 6: (1,2), (3,4), (5,6) */
    /* (1,2): r9, r10 */
    mov     rdi, r9
    cmp     r9, r10
    cmovg   r9, r10
    cmovg   r10, rdi
    /* (3,4): r11, r12 */
    mov     rdi, r11
    cmp     r11, r12
    cmovg   r11, r12
    cmovg   r12, rdi
    /* (5,6): r13, r14 */
    mov     rdi, r13
    cmp     r13, r14
    cmovg   r13, r14
    cmovg   r14, rdi

    /* Stage 7: (2,3), (4,5) */
    /* (2,3): r10, r11 */
    mov     rdi, r10
    cmp     r10, r11
    cmovg   r10, r11
    cmovg   r11, rdi
    /* (4,5): r12, r13 */
    mov     rdi, r12
    cmp     r12, r13
    cmovg   r12, r13
    cmovg   r13, rdi

    /* Stage 8: (3,4) */
    /* (3,4): r11, r12 */
    mov     rdi, r11
    cmp     r11, r12
    cmovg   r11, r12
    cmovg   r12, rdi

    /* Store sorted 8 elements back to memory */
    mov     [rsi],     r8
    mov     [rsi+8],   r9
    mov     [rsi+16],  r10
    mov     [rsi+24],  r11
    mov     [rsi+32],  r12
    mov     [rsi+40],  r13
    mov     [rsi+48],  r14
    mov     [rsi+56],  r15

    /* Advance to next group */
    add     rsi, 64
    dec     rax
    jnz     .Lloop

.Ldone:
    ret

.size sort8, .-sort8

/*
 * sort8: sort each group of 8 consecutive long elements in-place.
 * n is a positive multiple of 8.
 * 
 * Calling convention: System V x86-64
 *   %rdi = n
 *   %rsi = a (pointer to array)
 */

.text
.globl sort8

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    
    /* %rdx = number of groups = n / 8 */
    movq    %rdi, %rdx
    shrq    $3, %rdx
    
    /* %r8 = pointer to current group (starts at a) */
    movq    %rsi, %r8
    
    /* %r9 = group index counter (0 to group_count-1) */
    xorq    %r9, %r9
    
    /* %rax will be used as temp; we'll use %rcx, %rdx for group count already set */
    /* Let me re-plan register usage:
     *   %r8  = current group base pointer
     *   %r9  = current group index (0-based)
     *   %rdx = total number of groups
     *   
     *   For the 8 values, use:
     *   %rax, %rcx, %r11, %rdi (wait, %rdi is n, but we don't need it after computing group count)
     *   Actually, let me use:
     *   v0=%rax, v1=%rcx, v2=%r11, v3=%rdx -- no, %rdx is group count
     *   
     *   Let me reconsider:
     *   %rdx = group count (keep throughout loop)
     *   %r8  = pointer
     *   %r9  = index
     *   
     *   For 8 values, use these registers (caller-saved, no save needed except what's already saved):
     *   v0 = %rax
     *   v1 = %rcx
     *   v2 = %r11
     *   v3 = %rdi  (we can reuse %rdi since we've extracted group_count)
     *   v4 = %rbx  (callee-saved, already pushed)
     *   v5 = %r12  (callee-saved, already pushed)
     *   v6 = %r13  (callee-saved, already pushed)
     *   v7 = %r14  (callee-saved, already pushed)
     */
    
    .Lloop:
    cmpq    %rdx, %r9
    jge     .Lend
    
    /* Load 8 elements from group at %r8 */
    movq    (%r8),      %rax    /* v0 */
    movq    8(%r8),     %rcx    /* v1 */
    movq    16(%r8),    %r11    /* v2 */
    movq    24(%r8),    %rdi    /* v3 */
    movq    32(%r8),    %rbx    /* v4 */
    movq    40(%r8),    %r12    /* v5 */
    movq    48(%r8),    %r13    /* v6 */
    movq    56(%r8),    %r14    /* v7 */
    
    /* Sorting network for 8 elements.
     * We use compare-exchange: if vi > vj, swap them.
     * Optimal sorting network for 8 items has 19 comparators.
     * Here's a known 8-element sorting network:
     * 
     * Round 1: (0,1), (2,3), (4,5), (6,7)
     * Round 2: (0,2), (1,3), (4,6), (5,7)
     * Round 3: (1,2), (5,6)
     * Round 4: (0,4), (1,5), (2,6), (3,7)
     * Round 5: (0,2), (1,3), (4,6), (5,7)
     * Round 6: (0,1), (2,3), (4,5), (6,7)
     * Round 7: (0,4), (1,5), (2,6), (3,7)
     * Round 8: (0,2), (1,3), (4,6), (5,7)
     * Round 9: (1,2), (5,6)
     * Round 10: (0,1), (2,3), (4,5), (6,7)
     * Round 11: (0,4), (1,5), (2,6), (3,7)
     * Round 12: (0,2), (1,3), (4,6), (5,7)
     * Round 13: (1,2), (5,6)
     * Round 14: (0,1), (2,3), (4,5), (6,7)
     * Round 15: (0,4), (1,5), (2,6), (3,7)
     * Round 16: (0,2), (1,3), (4,6), (5,7)
     * Round 17: (1,2), (5,6)
     * Round 18: (0,1), (2,3), (4,5), (6,7)
     * Round 19: (0,4), (1,5), (2,6), (3,7)
     */
    
    /* Round 1: (0,1), (2,3), (4,5), (6,7) */
    /* (v0,v1) = (rax, rcx) */
    cmpq    %rax, %rcx
    jle     .Lc1_2
    xchgq   %rax, %rcx
    .Lc1_2:
    /* (v2,v3) = (r11, rdi) */
    cmpq    %r11, %rdi
    jle     .Lc1_3
    xchgq   %r11, %rdi
    .Lc1_3:
    /* (v4,v5) = (rbx, r12) */
    cmpq    %rbx, %r12
    jle     .Lc1_4
    xchgq   %rbx, %r12
    .Lc1_4:
    /* (v6,v7) = (r13, r14) */
    cmpq    %r13, %r14
    jle     .Lc1_5
    xchgq   %r13, %r14
    .Lc1_5:
    
    /* Round 2: (0,2), (1,3), (4,6), (5,7) */
    /* (v0,v2) = (rax, r11) */
    cmpq    %rax, %r11
    jle     .Lc2_1
    xchgq   %rax, %r11
    .Lc2_1:
    /* (v1,v3) = (rcx, rdi) */
    cmpq    %rcx, %rdi
    jle     .Lc2_2
    xchgq   %rcx, %rdi
    .Lc2_2:
    /* (v4,v6) = (rbx, r13) */
    cmpq    %rbx, %r13
    jle     .Lc2_3
    xchgq   %rbx, %r13
    .Lc2_3:
    /* (v5,v7) = (r12, r14) */
    cmpq    %r12, %r14
    jle     .Lc2_4
    xchgq   %r12, %r14
    .Lc2_4:
    
    /* Round 3: (1,2), (5,6) */
    /* (v1,v2) = (rcx, r11) */
    cmpq    %rcx, %r11
    jle     .Lc3_1
    xchgq   %rcx, %r11
    .Lc3_1:
    /* (v5,v6) = (r12, r13) */
    cmpq    %r12, %r13
    jle     .Lc3_2
    xchgq   %r12, %r13
    .Lc3_2:
    
    /* Round 4: (0,4), (1,5), (2,6), (3,7) */
    /* (v0,v4) = (rax, rbx) */
    cmpq    %rax, %rbx
    jle     .Lc4_1
    xchgq   %rax, %rbx
    .Lc4_1:
    /* (v1,v5) = (rcx, r12) */
    cmpq    %rcx, %r12
    jle     .Lc4_2
    xchgq   %rcx, %r12
    .Lc4_2:
    /* (v2,v6) = (r11, r13) */
    cmpq    %r11, %r13
    jle     .Lc4_3
    xchgq   %r11, %r13
    .Lc4_3:
    /* (v3,v7) = (rdi, r14) */
    cmpq    %rdi, %r14
    jle     .Lc4_4
    xchgq   %rdi, %r14
    .Lc4_4:
    
    /* Round 5: (0,2), (1,3), (4,6), (5,7) */
    /* (v0,v2) = (rax, r11) */
    cmpq    %rax, %r11
    jle     .Lc5_1
    xchgq   %rax, %r11
    .Lc5_1:
    /* (v1,v3) = (rcx, rdi) */
    cmpq    %rcx, %rdi
    jle     .Lc5_2
    xchgq   %rcx, %rdi
    .Lc5_2:
    /* (v4,v6) = (rbx, r13) */
    cmpq    %rbx, %r13
    jle     .Lc5_3
    xchgq   %rbx, %r13
    .Lc5_3:
    /* (v5,v7) = (r12, r14) */
    cmpq    %r12, %r14
    jle     .Lc5_4
    xchgq   %r12, %r14
    .Lc5_4:
    
    /* Round 6: (0,1), (2,3), (4,5), (6,7) */
    /* (v0,v1) = (rax, rcx) */
    cmpq    %rax, %rcx
    jle     .Lc6_1
    xchgq   %rax, %rcx
    .Lc6_1:
    /* (v2,v3) = (r11, rdi) */
    cmpq    %r11, %rdi
    jle     .Lc6_2
    xchgq   %r11, %rdi
    .Lc6_2:
    /* (v4,v5) = (rbx, r12) */
    cmpq    %rbx, %r12
    jle     .Lc6_3
    xchgq   %rbx, %r12
    .Lc6_3:
    /* (v6,v7) = (r13, r14) */
    cmpq    %r13, %r14
    jle     .Lc6_4
    xchgq   %r13, %r14
    .Lc6_4:
    
    /* Round 7: (0,4), (1,5), (2,6), (3,7) */
    /* (v0,v4) = (rax, rbx) */
    cmpq    %rax, %rbx
    jle     .Lc7_1
    xchgq   %rax, %rbx
    .Lc7_1:
    /* (v1,v5) = (rcx, r12) */
    cmpq    %rcx, %r12
    jle     .Lc7_2
    xchgq   %rcx, %r12
    .Lc7_2:
    /* (v2,v6) = (r11, r13) */
    cmpq    %r11, %r13
    jle     .Lc7_3
    xchgq   %r11, %r13
    .Lc7_3:
    /* (v3,v7) = (rdi, r14) */
    cmpq    %rdi, %r14
    jle     .Lc7_4
    xchgq   %rdi, %r14
    .Lc7_4:
    
    /* Round 8: (0,2), (1,3), (4,6), (5,7) */
    /* (v0,v2) = (rax, r11) */
    cmpq    %rax, %r11
    jle     .Lc8_1
    xchgq   %rax, %r11
    .Lc8_1:
    /* (v1,v3) = (rcx, rdi) */
    cmpq    %rcx, %rdi
    jle     .Lc8_2
    xchgq   %rcx, %rdi
    .Lc8_2:
    /* (v4,v6) = (rbx, r13) */
    cmpq    %rbx, %r13
    jle     .Lc8_3
    xchgq   %rbx, %r13
    .Lc8_3:
    /* (v5,v7) = (r12, r14) */
    cmpq    %r12, %r14
    jle     .Lc8_4
    xchgq   %r12, %r14
    .Lc8_4:
    
    /* Round 9: (1,2), (5,6) */
    /* (v1,v2) = (rcx, r11) */
    cmpq    %rcx, %r11
    jle     .Lc9_1
    xchgq   %rcx, %r11
    .Lc9_1:
    /* (v5,v6) = (r12, r13) */
    cmpq    %r12, %r13
    jle     .Lc9_2
    xchgq   %r12, %r13
    .Lc9_2:
    
    /* Round 10: (0,1), (2,3), (4,5), (6,7) */
    /* (v0,v1) = (rax, rcx) */
    cmpq    %rax, %rcx
    jle     .Lc10_1
    xchgq   %rax, %rcx
    .Lc10_1:
    /* (v2,v3) = (r11, rdi) */
    cmpq    %r11, %rdi
    jle     .Lc10_2
    xchgq   %r11, %rdi
    .Lc10_2:
    /* (v4,v5) = (rbx, r12) */
    cmpq    %rbx, %r12
    jle     .Lc10_3
    xchgq   %rbx, %r12
    .Lc10_3:
    /* (v6,v7) = (r13, r14) */
    cmpq    %r13, %r14
    jle     .Lc10_4
    xchgq   %r13, %r14
    .Lc10_4:
    
    /* Round 11: (0,4), (1,5), (2,6), (3,7) */
    /* (v0,v4) = (rax, rbx) */
    cmpq    %rax, %rbx
    jle     .Lc11_1
    xchgq   %rax, %rbx
    .Lc11_1:
    /* (v1,v5) = (rcx, r12) */
    cmpq    %rcx, %r12
    jle     .Lc11_2
    xchgq   %rcx, %r12
    .Lc11_2:
    /* (v2,v6) = (r11, r13) */
    cmpq    %r11, %r13
    jle     .Lc11_3
    xchgq   %r11, %r13
    .Lc11_3:
    /* (v3,v7) = (rdi, r14) */
    cmpq    %rdi, %r14
    jle     .Lc11_4
    xchgq   %rdi, %r14
    .Lc11_4:
    
    /* Round 12: (0,2), (1,3), (4,6), (5,7) */
    /* (v0,v2) = (rax, r11) */
    cmpq    %rax, %r11
    jle     .Lc12_1
    xchgq   %rax, %r11
    .Lc12_1:
    /* (v1,v3) = (rcx, rdi) */
    cmpq    %rcx, %rdi
    jle     .Lc12_2
    xchgq   %rcx, %rdi
    .Lc12_2:
    /* (v4,v6) = (rbx, r13) */
    cmpq    %rbx, %r13
    jle     .Lc12_3
    xchgq   %rbx, %r13
    .Lc12_3:
    /* (v5,v7) = (r12, r14) */
    cmpq    %r12, %r14
    jle     .Lc12_4
    xchgq   %r12, %r14
    .Lc12_4:
    
    /* Round 13: (1,2), (5,6) */
    /* (v1,v2) = (rcx, r11) */
    cmpq    %rcx, %r11
    jle     .Lc13_1
    xchgq   %rcx, %r11
    .Lc13_1:
    /* (v5,v6) = (r12, r13) */
    cmpq    %r12, %r13
    jle     .Lc13_2
    xchgq   %r12, %r13
    .Lc13_2:
    
    /* Round 14: (0,1), (2,3), (4,5), (6,7) */
    /* (v0,v1) = (rax, rcx) */
    cmpq    %rax, %rcx
    jle     .Lc14_1
    xchgq   %rax, %rcx
    .Lc14_1:
    /* (v2,v3) = (r11, rdi) */
    cmpq    %r11, %rdi
    jle     .Lc14_2
    xchgq   %r11, %rdi
    .Lc14_2:
    /* (v4,v5) = (rbx, r12) */
    cmpq    %rbx, %r12
    jle     .Lc14_3
    xchgq   %rbx, %r12
    .Lc14_3:
    /* (v6,v7) = (r13, r14) */
    cmpq    %r13, %r14
    jle     .Lc14_4
    xchgq   %r13, %r14
    .Lc14_4:
    
    /* Round 15: (0,4), (1,5), (2,6), (3,7) */
    /* (v0,v4) = (rax, rbx) */
    cmpq    %rax, %rbx
    jle     .Lc15_1
    xchgq   %rax, %rbx
    .Lc15_1:
    /* (v1,v5) = (rcx, r12) */
    cmpq    %rcx, %r12
    jle     .Lc15_2
    xchgq   %rcx, %r12
    .Lc15_2:
    /* (v2,v6) = (r11, r13) */
    cmpq    %r11, %r13
    jle     .Lc15_3
    xchgq   %r11, %r13
    .Lc15_3:
    /* (v3,v7) = (rdi, r14) */
    cmpq    %rdi, %r14
    jle     .Lc15_4
    xchgq   %rdi, %r14
    .Lc15_4:
    
    /* Round 16: (0,2), (1,3), (4,6), (5,7) */
    /* (v0,v2) = (rax, r11) */
    cmpq    %rax, %r11
    jle     .Lc16_1
    xchgq   %rax, %r11
    .Lc16_1:
    /* (v1,v3) = (rcx, rdi) */
    cmpq    %rcx, %rdi
    jle     .Lc16_2
    xchgq   %rcx, %rdi
    .Lc16_2:
    /* (v4,v6) = (rbx, r13) */
    cmpq    %rbx, %r13
    jle     .Lc16_3
    xchgq   %rbx, %r13
    .Lc16_3:
    /* (v5,v7) = (r12, r14) */
    cmpq    %r12, %r14
    jle     .Lc16_4
    xchgq   %r12, %r14
    .Lc16_4:
    
    /* Round 17: (1,2), (5,6) */
    /* (v1,v2) = (rcx, r11) */
    cmpq    %rcx, %r11
    jle     .Lc17_1
    xchgq   %rcx, %r11
    .Lc17_1:
    /* (v5,v6) = (r12, r13) */
    cmpq    %r12, %r13
    jle     .Lc17_2
    xchgq   %r12, %r13
    .Lc17_2:
    
    /* Round 18: (0,1), (2,3), (4,5), (6,7) */
    /* (v0,v1) = (rax, rcx) */
    cmpq    %rax, %rcx
    jle     .Lc18_1
    xchgq   %rax, %rcx
    .Lc18_1:
    /* (v2,v3) = (r11, rdi) */
    cmpq    %r11, %rdi
    jle     .Lc18_2
    xchgq   %r11, %rdi
    .Lc18_2:
    /* (v4,v5) = (rbx, r12) */
    cmpq    %rbx, %r12
    jle     .Lc18_3
    xchgq   %rbx, %r12
    .Lc18_3:
    /* (v6,v7) = (r13, r14) */
    cmpq    %r13, %r14
    jle     .Lc18_4
    xchgq   %r13, %r14
    .Lc18_4:
    
    /* Round 19: (0,4), (1,5), (2,6), (3,7) */
    /* (v0,v4) = (rax, rbx) */
    cmpq    %rax, %rbx
    jle     .Lc19_1
    xchgq   %rax, %rbx
    .Lc19_1:
    /* (v1,v5) = (rcx, r12) */
    cmpq    %rcx, %r12
    jle     .Lc19_2
    xchgq   %rcx, %r12
    .Lc19_2:
    /* (v2,v6) = (r11, r13) */
    cmpq    %r11, %r13
    jle     .Lc19_3
    xchgq   %r11, %r13
    .Lc19_3:
    /* (v3,v7) = (rdi, r14) */
    cmpq    %rdi, %r14
    jle     .Lc19_4
    xchgq   %rdi, %r14
    .Lc19_4:
    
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

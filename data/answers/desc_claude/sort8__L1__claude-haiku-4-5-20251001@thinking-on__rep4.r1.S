.globl sort8

sort8:
    push %rbx          # Save callee-saved register rbx
    
    # rdi = n (total number of elements)
    # rsi = a (pointer to array)
    
    xor %r10, %r10         # r10 = group index
    
.group_loop:
    # Check if we've processed all groups
    mov %r10, %rax
    shl $3, %rax           # rax = group_index * 8
    cmp %rdi, %rax
    jge .done
    
    # Calculate byte offset and set r9 to point to this group
    mov %r10, %rax
    shl $6, %rax           # rax = group_index * 64 (byte offset for 8 64-bit values)
    mov %rsi, %r9
    add %rax, %r9          # r9 = address of start of this group
    
    # --- Bitonic Sorting Network for 8 Elements ---
    
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    movq 0(%r9), %rax
    movq 8(%r9), %rbx
    cmp %rbx, %rax
    jle .s1_01_skip
    movq %rbx, 0(%r9)
    movq %rax, 8(%r9)
.s1_01_skip:
    movq 16(%r9), %rax
    movq 24(%r9), %rbx
    cmp %rbx, %rax
    jle .s1_23_skip
    movq %rbx, 16(%r9)
    movq %rax, 24(%r9)
.s1_23_skip:
    movq 32(%r9), %rax
    movq 40(%r9), %rbx
    cmp %rbx, %rax
    jle .s1_45_skip
    movq %rbx, 32(%r9)
    movq %rax, 40(%r9)
.s1_45_skip:
    movq 48(%r9), %rax
    movq 56(%r9), %rbx
    cmp %rbx, %rax
    jle .s1_67_skip
    movq %rbx, 48(%r9)
    movq %rax, 56(%r9)
.s1_67_skip:
    
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    movq 0(%r9), %rax
    movq 16(%r9), %rbx
    cmp %rbx, %rax
    jle .s2_02_skip
    movq %rbx, 0(%r9)
    movq %rax, 16(%r9)
.s2_02_skip:
    movq 8(%r9), %rax
    movq 24(%r9), %rbx
    cmp %rbx, %rax
    jle .s2_13_skip
    movq %rbx, 8(%r9)
    movq %rax, 24(%r9)
.s2_13_skip:
    movq 32(%r9), %rax
    movq 48(%r9), %rbx
    cmp %rbx, %rax
    jle .s2_46_skip
    movq %rbx, 32(%r9)
    movq %rax, 48(%r9)
.s2_46_skip:
    movq 40(%r9), %rax
    movq 56(%r9), %rbx
    cmp %rbx, %rax
    jle .s2_57_skip
    movq %rbx, 40(%r9)
    movq %rax, 56(%r9)
.s2_57_skip:
    
    # Stage 3: (1,2), (5,6)
    movq 8(%r9), %rax
    movq 16(%r9), %rbx
    cmp %rbx, %rax
    jle .s3_12_skip
    movq %rbx, 8(%r9)
    movq %rax, 16(%r9)
.s3_12_skip:
    movq 40(%r9), %rax
    movq 48(%r9), %rbx
    cmp %rbx, %rax
    jle .s3_56_skip
    movq %rbx, 40(%r9)
    movq %rax, 48(%r9)
.s3_56_skip:
    
    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    movq 0(%r9), %rax
    movq 32(%r9), %rbx
    cmp %rbx, %rax
    jle .s4_04_skip
    movq %rbx, 0(%r9)
    movq %rax, 32(%r9)
.s4_04_skip:
    movq 8(%r9), %rax
    movq 40(%r9), %rbx
    cmp %rbx, %rax
    jle .s4_15_skip
    movq %rbx, 8(%r9)
    movq %rax, 40(%r9)
.s4_15_skip:
    movq 16(%r9), %rax
    movq 48(%r9), %rbx
    cmp %rbx, %rax
    jle .s4_26_skip
    movq %rbx, 16(%r9)
    movq %rax, 48(%r9)
.s4_26_skip:
    movq 24(%r9), %rax
    movq 56(%r9), %rbx
    cmp %rbx, %rax
    jle .s4_37_skip
    movq %rbx, 24(%r9)
    movq %rax, 56(%r9)
.s4_37_skip:
    
    # Stage 5: (1,4), (2,5), (3,6)
    movq 8(%r9), %rax
    movq 32(%r9), %rbx
    cmp %rbx, %rax
    jle .s5_14_skip
    movq %rbx, 8(%r9)
    movq %rax, 32(%r9)
.s5_14_skip:
    movq 16(%r9), %rax
    movq 40(%r9), %rbx
    cmp %rbx, %rax
    jle .s5_25_skip
    movq %rbx, 16(%r9)
    movq %rax, 40(%r9)
.s5_25_skip:
    movq 24(%r9), %rax
    movq 48(%r9), %rbx
    cmp %rbx, %rax
    jle .s5_36_skip
    movq %rbx, 24(%r9)
    movq %rax, 48(%r9)
.s5_36_skip:
    
    # Stage 6: (2,4), (3,5)
    movq 16(%r9), %rax
    movq 32(%r9), %rbx
    cmp %rbx, %rax
    jle .s6_24_skip
    movq %rbx, 16(%r9)
    movq %rax, 32(%r9)
.s6_24_skip:
    movq 24(%r9), %rax
    movq 40(%r9), %rbx
    cmp %rbx, %rax
    jle .s6_35_skip
    movq %rbx, 24(%r9)
    movq %rax, 40(%r9)
.s6_35_skip:
    
    # Stage 7: (1,2), (3,4), (5,6)
    movq 8(%r9), %rax
    movq 16(%r9), %rbx
    cmp %rbx, %rax
    jle .s7_12_skip
    movq %rbx, 8(%r9)
    movq %rax, 16(%r9)
.s7_12_skip:
    movq 24(%r9), %rax
    movq 32(%r9), %rbx
    cmp %rbx, %rax
    jle .s7_34_skip
    movq %rbx, 24(%r9)
    movq %rax, 32(%r9)
.s7_34_skip:
    movq 40(%r9), %rax
    movq 48(%r9), %rbx
    cmp %rbx, %rax
    jle .s7_56_skip
    movq %rbx, 40(%r9)
    movq %rax, 48(%r9)
.s7_56_skip:
    
    # Stage 8: (2,3), (4,5)
    movq 16(%r9), %rax
    movq 24(%r9), %rbx
    cmp %rbx, %rax
    jle .s8_23_skip
    movq %rbx, 16(%r9)
    movq %rax, 24(%r9)
.s8_23_skip:
    movq 32(%r9), %rax
    movq 40(%r9), %rbx
    cmp %rbx, %rax
    jle .s8_45_skip
    movq %rbx, 32(%r9)
    movq %rax, 40(%r9)
.s8_45_skip:
    
    # --- End of Sorting Network ---
    
    inc %r10
    jmp .group_loop
    
.done:
    pop %rbx           # Restore callee-saved register rbx
    ret

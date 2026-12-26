.global sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # We'll sort groups of 8 elements using a bitonic sorting network
    # Each element is a 64-bit long
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    # r12 = n
    mov %rdi, %r12
    
    # Check if n <= 0
    cmp $0, %r12
    jle .sort8_done
    
    # rbx = current group index
    xor %rbx, %rbx
    
.sort8_loop:
    # Check if we've processed all groups
    imul $8, %rbx, %rax
    cmp %rax, %r12
    jle .sort8_done
    
    # Load 8 elements from a + 8*rbx*8 bytes = a + 64*rbx bytes
    mov %rbx, %rax
    imul $64, %rax
    add %rsi, %rax
    
    # rax now points to the start of the current group
    # Load all 8 longs into xmm registers and sort them
    
    movq (%rax), %xmm0      # a[0]
    movq 8(%rax), %xmm1     # a[1]
    movq 16(%rax), %xmm2    # a[2]
    movq 24(%rax), %xmm3    # a[3]
    movq 32(%rax), %xmm4    # a[4]
    movq 40(%rax), %xmm5    # a[5]
    movq 48(%rax), %xmm6    # a[6]
    movq 56(%rax), %xmm7    # a[7]
    
    # Now perform bitonic sorting network for 8 elements
    # Using comparisons and swaps via min/max operations
    
    # Stage 1: Compare (0,1), (2,3), (4,5), (6,7)
    movq %xmm0, %r8
    movq %xmm1, %r9
    cmp %r8, %r9
    jge .s1_01
    mov %r9, %r8
    mov %r8, %xmm0
    mov %r9, %xmm1
    jmp .s1_01
.s1_01:
    movq %xmm2, %r8
    movq %xmm3, %r9
    cmp %r8, %r9
    jge .s1_23
    xchg %r8, %r9
.s1_23:
    movq %r8, %xmm2
    movq %r9, %xmm3
    
    movq %xmm4, %r8
    movq %xmm5, %r9
    cmp %r8, %r9
    jge .s1_45
    xchg %r8, %r9
.s1_45:
    movq %r8, %xmm4
    movq %r9, %xmm5
    
    movq %xmm6, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jge .s1_67
    xchg %r8, %r9
.s1_67:
    movq %r8, %xmm6
    movq %r9, %xmm7
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    movq %xmm0, %r8
    movq %xmm2, %r9
    cmp %r8, %r9
    jle .s2_02
    xchg %r8, %r9
.s2_02:
    movq %r8, %xmm0
    movq %r9, %xmm2
    
    movq %xmm1, %r8
    movq %xmm3, %r9
    cmp %r8, %r9
    jle .s2_13
    xchg %r8, %r9
.s2_13:
    movq %r8, %xmm1
    movq %r9, %xmm3
    
    movq %xmm4, %r8
    movq %xmm6, %r9
    cmp %r8, %r9
    jle .s2_46
    xchg %r8, %r9
.s2_46:
    movq %r8, %xmm4
    movq %r9, %xmm6
    
    movq %xmm5, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jle .s2_57
    xchg %r8, %r9
.s2_57:
    movq %r8, %xmm5
    movq %r9, %xmm7
    
    # Stage 3: Compare (0,1), (2,3), (4,5), (6,7)
    movq %xmm0, %r8
    movq %xmm1, %r9
    cmp %r8, %r9
    jle .s3_01
    xchg %r8, %r9
.s3_01:
    movq %r8, %xmm0
    movq %r9, %xmm1
    
    movq %xmm2, %r8
    movq %xmm3, %r9
    cmp %r8, %r9
    jle .s3_23
    xchg %r8, %r9
.s3_23:
    movq %r8, %xmm2
    movq %r9, %xmm3
    
    movq %xmm4, %r8
    movq %xmm5, %r9
    cmp %r8, %r9
    jle .s3_45
    xchg %r8, %r9
.s3_45:
    movq %r8, %xmm4
    movq %r9, %xmm5
    
    movq %xmm6, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jle .s3_67
    xchg %r8, %r9
.s3_67:
    movq %r8, %xmm6
    movq %r9, %xmm7
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    movq %xmm0, %r8
    movq %xmm4, %r9
    cmp %r8, %r9
    jle .s4_04
    xchg %r8, %r9
.s4_04:
    movq %r8, %xmm0
    movq %r9, %xmm4
    
    movq %xmm1, %r8
    movq %xmm5, %r9
    cmp %r8, %r9
    jle .s4_15
    xchg %r8, %r9
.s4_15:
    movq %r8, %xmm1
    movq %r9, %xmm5
    
    movq %xmm2, %r8
    movq %xmm6, %r9
    cmp %r8, %r9
    jle .s4_26
    xchg %r8, %r9
.s4_26:
    movq %r8, %xmm2
    movq %r9, %xmm6
    
    movq %xmm3, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jle .s4_37
    xchg %r8, %r9
.s4_37:
    movq %r8, %xmm3
    movq %r9, %xmm7
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
    movq %xmm0, %r8
    movq %xmm2, %r9
    cmp %r8, %r9
    jle .s5_02
    xchg %r8, %r9
.s5_02:
    movq %r8, %xmm0
    movq %r9, %xmm2
    
    movq %xmm1, %r8
    movq %xmm3, %r9
    cmp %r8, %r9
    jle .s5_13
    xchg %r8, %r9
.s5_13:
    movq %r8, %xmm1
    movq %r9, %xmm3
    
    movq %xmm4, %r8
    movq %xmm6, %r9
    cmp %r8, %r9
    jle .s5_46
    xchg %r8, %r9
.s5_46:
    movq %r8, %xmm4
    movq %r9, %xmm6
    
    movq %xmm5, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jle .s5_57
    xchg %r8, %r9
.s5_57:
    movq %r8, %xmm5
    movq %r9, %xmm7
    
    # Stage 6: Compare (0,1), (2,3), (4,5), (6,7)
    movq %xmm0, %r8
    movq %xmm1, %r9
    cmp %r8, %r9
    jle .s6_01
    xchg %r8, %r9
.s6_01:
    movq %r8, %xmm0
    movq %r9, %xmm1
    
    movq %xmm2, %r8
    movq %xmm3, %r9
    cmp %r8, %r9
    jle .s6_23
    xchg %r8, %r9
.s6_23:
    movq %r8, %xmm2
    movq %r9, %xmm3
    
    movq %xmm4, %r8
    movq %xmm5, %r9
    cmp %r8, %r9
    jle .s6_45
    xchg %r8, %r9
.s6_45:
    movq %r8, %xmm4
    movq %r9, %xmm5
    
    movq %xmm6, %r8
    movq %xmm7, %r9
    cmp %r8, %r9
    jle .s6_67
    xchg %r8, %r9
.s6_67:
    movq %r8, %xmm6
    movq %r9, %xmm7
    
    # Write back the sorted elements
    movq %xmm0, (%rax)
    movq %xmm1, 8(%rax)
    movq %xmm2, 16(%rax)
    movq %xmm3, 24(%rax)
    movq %xmm4, 32(%rax)
    movq %xmm5, 40(%rax)
    movq %xmm6, 48(%rax)
    movq %xmm7, 56(%rax)
    
    # Move to next group
    inc %rbx
    jmp .sort8_loop
    
.sort8_done:
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n
    # rsi = a
    # n is a positive multiple of 8
    # Each group of 8 elements (64 bytes) is sorted independently
    
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %rbx
    shr $3, %rbx          # rbx = n/8 = number of groups
    mov %rbx, %r12        # r12 = loop counter
    
.L_groups_loop:
    test %r12, %r12
    jle .L_done
    
    # Load 8 qwords from rsi
    mov (%rsi), %rax
    mov 8(%rsi), %rcx
    mov 16(%rsi), %rdx
    mov 24(%rsi), %rbx
    mov 32(%rsi), %rbp
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15
    
    # Sort 8 elements using a correct sorting network
    # Using the optimal 19-comparison sorting network for 8 elements
    
    # The network (from Batcher's odd-even merge sort / known optimal network):
    # 
    # Round 1: (0,1), (2,3), (4,5), (6,7)
    # Round 2: (0,2), (1,3), (4,6), (5,7)
    # Round 3: (0,4), (1,5), (2,6), (3,7)
    # Round 4: (2,4), (3,5), (1,6), (0,7)
    # Round 5: (3,4), (1,2), (5,6), (1,4), (3,6)
    # Round 6: (2,3), (4,5)
    # Round 7: (2,4)
    
    # Let me use a verified network. Here's one from Knuth's TAOCP Vol 3:
    # For 8 elements, a known 19-comparison network:
    #
    # (0,1), (2,3), (4,5), (6,7)     - 4
    # (0,2), (1,3), (4,6), (5,7)     - 4
    # (0,4), (1,5), (2,6), (3,7)     - 4
    # (0,2), (1,4), (3,6), (5,7)     - 4
    # (1,3), (4,6)                    - 2
    # (2,4)                           - 1
    # Total: 19
    
    # Map: 0=rax, 1=rcx, 2=rdx, 3=rbx, 4=rbp, 5=r13, 6=r14, 7=r15
    
    # (0,1): rax, rcx
    cmp %rcx, %rax
    jle .L_ce_1
    xchg %rax, %rcx
.L_ce_1:
    
    # (2,3): rdx, rbx
    cmp %rbx, %rdx
    jle .L_ce_2
    xchg %rdx, %rbx
.L_ce_2:
    
    # (4,5): rbp, r13
    cmp %r13, %rbp
    jle .L_ce_3
    xchg %rbp, %r13
.L_ce_3:
    
    # (6,7): r14, r15
    cmp %r15, %r14
    jle .L_ce_4
    xchg %r14, %r15
.L_ce_4:
    
    # (0,2): rax, rdx
    cmp %rdx, %rax
    jle .L_ce_5
    xchg %rax, %rdx
.L_ce_5:
    
    # (1,3): rcx, rbx
    cmp %rbx, %rcx
    jle .L_ce_6
    xchg %rcx, %rbx
.L_ce_6:
    
    # (4,6): rbp, r14
    cmp %r14, %rbp
    jle .L_ce_7
    xchg %rbp, %r14
.L_ce_7:
    
    # (5,7): r13, r15
    cmp %r15, %r13
    jle .L_ce_8
    xchg %r13, %r15
.L_ce_8:
    
    # (0,4): rax, rbp
    cmp %rbp, %rax
    jle .L_ce_9
    xchg %rax, %rbp
.L_ce_9:
    
    # (1,5): rcx, r13
    cmp %r13, %rcx
    jle .L_ce_10
    xchg %rcx, %r13
.L_ce_10:
    
    # (2,6): rdx, r14
    cmp %r14, %rdx
    jle .L_ce_11
    xchg %rdx, %r14
.L_ce_11:
    
    # (3,7): rbx, r15
    cmp %r15, %rbx
    jle .L_ce_12
    xchg %rbx, %r15
.L_ce_12:
    
    # (0,2): rax, rdx
    cmp %rdx, %rax
    jle .L_ce_13
    xchg %rax, %rdx
.L_ce_13:
    
    # (1,4): rcx, rbp
    cmp %rbp, %rcx
    jle .L_ce_14
    xchg %rcx, %rbp
.L_ce_14:
    
    # (3,6): rbx, r14
    cmp %r14, %rbx
    jle .L_ce_15
    xchg %rbx, %r14
.L_ce_15:
    
    # (5,7): r13, r15
    cmp %r15, %r13
    jle .L_ce_16
    xchg %r13, %r15
.L_ce_16:
    
    # (1,3): rcx, rbx
    cmp %rbx, %rcx
    jle .L_ce_17
    xchg %rcx, %rbx
.L_ce_17:
    
    # (4,6): rbp, r14
    cmp %r14, %rbp
    jle .L_ce_18
    xchg %rbp, %r14
.L_ce_18:
    
    # (2,4): rdx, rbp
    cmp %rbp, %rdx
    jle .L_ce_19
    xchg %rdx, %rbp
.L_ce_19:
    
    # Wait, that's only 19 comparisons but I need to verify this network is correct.
    # Let me use a different, well-known correct network.
    
    # Actually, let me just use insertion sort on 8 elements for correctness.
    # It's slower but guaranteed correct. 8 elements = at most 28 comparisons.
    
    # Reset and reload since we've been modifying registers
    mov (%rsi), %rax
    mov 8(%rsi), %rcx
    mov 16(%rsi), %rdx
    mov 24(%rsi), %rbx
    mov 32(%rsi), %rbp
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15
    
    # Insertion sort: for i from 1 to 7, insert element i into sorted portion [0..i-1]
    # Element 0 (rax) is the first element, already "sorted"
    
    # i=1: insert rcx into {rax}
    cmp %rax, %rcx
    jge .L_i1_done
    xchg %rax, %rcx
.L_i1_done:
    
    # i=2: insert rdx into {rax, rcx}
    cmp %rcx, %rdx
    jge .L_i2_a
    xchg %rcx, %rdx
    cmp %rax, %rdx
    jge .L_i2_done
    xchg %rax, %rdx
.L_i2_a:
    # already in position
.L_i2_done:
    
    # i=3: insert rbx into {rax, rcx, rdx}
    cmp %rdx, %rbx
    jge .L_i3_a
    xchg %rdx, %rbx
    cmp %rcx, %rbx
    jge .L_i3_b
    xchg %rcx, %rbx
    cmp %rax, %rbx
    jge .L_i3_done
    xchg %rax, %rbx
.L_i3_b:
.L_i3_done:
.L_i3_a:
    
    # i=4: insert rbp into {rax, rcx, rdx, rbx}
    cmp %rbx, %rbp
    jge .L_i4_a
    xchg %rbx, %rbp
    cmp %rdx, %rbp
    jge .L_i4_b
    xchg %rdx, %rbp
    cmp %rcx, %rbp
    jge .L_i4_c
    xchg %rcx, %rbp
    cmp %rax, %rbp
    jge .L_i4_done
    xchg %rax, %rbp
.L_i4_c:
.L_i4_done:
.L_i4_b:
.L_i4_a:
    
    # i=5: insert r13 into {rax, rcx, rdx, rbx, rbp}
    cmp %rbp, %r13
    jge .L_i5_a
    xchg %rbp, %r13
    cmp %rbx, %r13
    jge .L_i5_b
    xchg %rbx, %r13
    cmp %rdx, %r13
    jge .L_i5_c
    xchg %rdx, %r13
    cmp %rcx, %r13
    jge .L_i5_d
    xchg %rcx, %r13
    cmp %rax, %r13
    jge .L_i5_done
    xchg %rax, %r13
.L_i5_d:
.L_i5_done:
.L_i5_c:
.L_i5_b:
.L_i5_a:
    
    # i=6: insert r14 into {rax, rcx, rdx, rbx, rbp, r13}
    cmp %r13, %r14
    jge .L_i6_a
    xchg %r13, %r14
    cmp %rbp, %r14
    jge .L_i6_b
    xchg %rbp, %r14
    cmp %rbx, %r14
    jge .L_i6_c
    xchg %rbx, %r14
    cmp %rdx, %r14
    jge .L_i6_d
    xchg %rdx, %r14
    cmp %rcx, %r14
    jge .L_i6_e
    xchg %rcx, %r14
    cmp %rax, %r14
    jge .L_i6_done
    xchg %rax, %r14
.L_i6_e:
.L_i6_done:
.L_i6_d:
.L_i6_c:
.L_i6_b:
.L_i6_a:
    
    # i=7: insert r15 into {rax, rcx, rdx, rbx, rbp, r13, r14}
    cmp %r14, %r15
    jge .L_i7_a
    xchg %r14, %r15
    cmp %r13, %r15
    jge .L_i7_b
    xchg %r13, %r15
    cmp %rbp, %r15
    jge .L_i7_c
    xchg %rbp, %r15
    cmp %rbx, %r15
    jge .L_i7_d
    xchg %rbx, %r15
    cmp %rdx, %r15
    jge .L_i7_e
    xchg %rdx, %r15
    cmp %rcx, %r15
    jge .L_i7_f
    xchg %rcx, %r15
    cmp %rax, %r15
    jge .L_i7_done
    xchg %rax, %r15
.L_i7_f:
.L_i7_done:
.L_i7_e:
.L_i7_d:
.L_i7_c:
.L_i7_b:
.L_i7_a:
    
    # Write back sorted values
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %rbx, 24(%rsi)
    mov %rbp, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)
    
    # Advance to next group
    add $64, %rsi
    dec %r12
    jmp .L_groups_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size sort8, .-sort8

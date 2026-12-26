.globl sort8
sort8:
    xorq %r8, %r8           # offset = 0
    movq %rdi, %r9
    shlq $3, %r9            # r9 = n * 8 (total bytes)
    
.L_group_loop:
    cmpq %r9, %r8
    jge .L_done
    
    movq %rsi, %rax
    addq %r8, %rax          # rax = a + offset
    
    # {0, 1}
    movq 0(%rax), %r10
    movq 8(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_0_1
    movq %r11, 0(%rax)
    movq %r10, 8(%rax)
.L_skip_0_1:
    
    # {2, 3}
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_2_3
    movq %r11, 16(%rax)
    movq %r10, 24(%rax)
.L_skip_2_3:
    
    # {4, 5}
    movq 32(%rax), %r10
    movq 40(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_4_5
    movq %r11, 32(%rax)
    movq %r10, 40(%rax)
.L_skip_4_5:
    
    # {6, 7}
    movq 48(%rax), %r10
    movq 56(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_6_7
    movq %r11, 48(%rax)
    movq %r10, 56(%rax)
.L_skip_6_7:
    
    # {0, 2}
    movq 0(%rax), %r10
    movq 16(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_0_2
    movq %r11, 0(%rax)
    movq %r10, 16(%rax)
.L_skip_0_2:
    
    # {1, 3}
    movq 8(%rax), %r10
    movq 24(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_1_3
    movq %r11, 8(%rax)
    movq %r10, 24(%rax)
.L_skip_1_3:
    
    # {4, 6}
    movq 32(%rax), %r10
    movq 48(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_4_6
    movq %r11, 32(%rax)
    movq %r10, 48(%rax)
.L_skip_4_6:
    
    # {5, 7}
    movq 40(%rax), %r10
    movq 56(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_5_7
    movq %r11, 40(%rax)
    movq %r10, 56(%rax)
.L_skip_5_7:
    
    # {1, 2}
    movq 8(%rax), %r10
    movq 16(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_1_2
    movq %r11, 8(%rax)
    movq %r10, 16(%rax)
.L_skip_1_2:
    
    # {5, 6}
    movq 40(%rax), %r10
    movq 48(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_5_6
    movq %r11, 40(%rax)
    movq %r10, 48(%rax)
.L_skip_5_6:
    
    # {0, 4}
    movq 0(%rax), %r10
    movq 32(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_0_4
    movq %r11, 0(%rax)
    movq %r10, 32(%rax)
.L_skip_0_4:
    
    # {3, 7}
    movq 24(%rax), %r10
    movq 56(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_3_7
    movq %r11, 24(%rax)
    movq %r10, 56(%rax)
.L_skip_3_7:
    
    # {1, 5}
    movq 8(%rax), %r10
    movq 40(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_1_5
    movq %r11, 8(%rax)
    movq %r10, 40(%rax)
.L_skip_1_5:
    
    # {2, 6}
    movq 16(%rax), %r10
    movq 48(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_2_6
    movq %r11, 16(%rax)
    movq %r10, 48(%rax)
.L_skip_2_6:
    
    # {1, 4}
    movq 8(%rax), %r10
    movq 32(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_1_4
    movq %r11, 8(%rax)
    movq %r10, 32(%rax)
.L_skip_1_4:
    
    # {3, 6}
    movq 24(%rax), %r10
    movq 48(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_3_6
    movq %r11, 24(%rax)
    movq %r10, 48(%rax)
.L_skip_3_6:
    
    # {2, 4}
    movq 16(%rax), %r10
    movq 32(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_2_4
    movq %r11, 16(%rax)
    movq %r10, 32(%rax)
.L_skip_2_4:
    
    # {3, 5}
    movq 24(%rax), %r10
    movq 40(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_3_5
    movq %r11, 24(%rax)
    movq %r10, 40(%rax)
.L_skip_3_5:
    
    # {3, 4}
    movq 24(%rax), %r10
    movq 32(%rax), %r11
    cmpq %r11, %r10
    jle .L_skip_3_4
    movq %r11, 24(%rax)
    movq %r10, 32(%rax)
.L_skip_3_4:
    
    addq $64, %r8
    jmp .L_group_loop
    
.L_done:
    ret

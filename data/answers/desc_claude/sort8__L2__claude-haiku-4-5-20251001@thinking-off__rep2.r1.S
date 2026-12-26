.att_syntax prefix
.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jz .L_done
    
    xorq %r8, %r8           # r8 = chunk counter
    movq %rdi, %r9
    shrq $3, %r9            # r9 = n / 8 (number of chunks)
    
.L_chunk_loop:
    cmpq %r9, %r8
    jge .L_done
    
    # Process chunk starting at index r8*8
    movq %r8, %r10
    salq $3, %r10           # r10 = r8 * 8
    leaq (%rsi,%r10,8), %r11  # r11 = pointer to chunk start (rsi + r10*8)
    
    # Load 8 longs into registers
    movq (%r11), %rax       # a[0]
    movq 8(%r11), %rbx      # a[1]
    movq 16(%r11), %rcx     # a[2]
    movq 24(%r11), %rdx     # a[3]
    movq 32(%r11), %r12     # a[4]
    movq 40(%r11), %r13     # a[5]
    movq 48(%r11), %r14     # a[6]
    movq 56(%r11), %r15     # a[7]
    
    # Bitonic sorting network for 8 elements
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    jle .L_s1_01
    xchgq %rax, %rbx
.L_s1_01:
    cmpq %rdx, %rcx
    jle .L_s1_23
    xchgq %rcx, %rdx
.L_s1_23:
    cmpq %r13, %r12
    jle .L_s1_45
    xchgq %r12, %r13
.L_s1_45:
    cmpq %r15, %r14
    jle .L_s1_67
    xchgq %r14, %r15
.L_s1_67:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmpq %rcx, %rax
    jle .L_s2_02
    xchgq %rax, %rcx
.L_s2_02:
    cmpq %rdx, %rbx
    jle .L_s2_13
    xchgq %rbx, %rdx
.L_s2_13:
    cmpq %r14, %r12
    jle .L_s2_46
    xchgq %r12, %r14
.L_s2_46:
    cmpq %r15, %r13
    jle .L_s2_57
    xchgq %r13, %r15
.L_s2_57:
    
    # Stage 3: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    jle .L_s3_01
    xchgq %rax, %rbx
.L_s3_01:
    cmpq %rdx, %rcx
    jle .L_s3_23
    xchgq %rcx, %rdx
.L_s3_23:
    cmpq %r13, %r12
    jle .L_s3_45
    xchgq %r12, %r13
.L_s3_45:
    cmpq %r15, %r14
    jle .L_s3_67
    xchgq %r14, %r15
.L_s3_67:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmpq %r12, %rax
    jle .L_s4_04
    xchgq %rax, %r12
.L_s4_04:
    cmpq %r13, %rbx
    jle .L_s4_15
    xchgq %rbx, %r13
.L_s4_15:
    cmpq %r14, %rcx
    jle .L_s4_26
    xchgq %rcx, %r14
.L_s4_26:
    cmpq %r15, %rdx
    jle .L_s4_37
    xchgq %rdx, %r15
.L_s4_37:
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
    cmpq %rcx, %rax
    jle .L_s5_02
    xchgq %rax, %rcx
.L_s5_02:
    cmpq %rdx, %rbx
    jle .L_s5_13
    xchgq %rbx, %rdx
.L_s5_13:
    cmpq %r14, %r12
    jle .L_s5_46
    xchgq %r12, %r14
.L_s5_46:
    cmpq %r15, %r13
    jle .L_s5_57
    xchgq %r13, %r15
.L_s5_57:
    
    # Stage 6: Compare (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    jle .L_s6_01
    xchgq %rax, %rbx
.L_s6_01:
    cmpq %rdx, %rcx
    jle .L_s6_23
    xchgq %rcx, %rdx
.L_s6_23:
    cmpq %r13, %r12
    jle .L_s6_45
    xchgq %r12, %r13
.L_s6_45:
    cmpq %r15, %r14
    jle .L_s6_67
    xchgq %r14, %r15
.L_s6_67:
    
    # Store sorted values back
    movq %rax, (%r11)
    movq %rbx, 8(%r11)
    movq %rcx, 16(%r11)
    movq %rdx, 24(%r11)
    movq %r12, 32(%r11)
    movq %r13, 40(%r11)
    movq %r14, 48(%r11)
    movq %r15, 56(%r11)
    
    incq %r8
    jmp .L_chunk_loop
    
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

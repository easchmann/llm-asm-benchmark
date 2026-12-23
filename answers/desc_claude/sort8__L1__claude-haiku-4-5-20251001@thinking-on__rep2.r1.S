.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of longs)
    
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rax
    shrq $3, %rax          # rax = n / 8 (number of groups)
    xorq %rcx, %rcx        # rcx = group counter
    
.loop_groups:
    cmpq %rcx, %rax
    jle .done
    
    movq %rcx, %rdx
    shlq $6, %rdx          # rdx = group offset (rcx * 64 bytes)
    
    # Load 8 longs into r8-r15
    movq (%rsi, %rdx), %r8
    movq 8(%rsi, %rdx), %r9
    movq 16(%rsi, %rdx), %r10
    movq 24(%rsi, %rdx), %r11
    movq 32(%rsi, %rdx), %r12
    movq 40(%rsi, %rdx), %r13
    movq 48(%rsi, %rdx), %r14
    movq 56(%rsi, %rdx), %r15
    
    # Bubble sort unrolled for 8 elements
    
    # Pass 1: all pairs
    cmpq %r9, %r8; jle .p1_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p1_b:  cmpq %r10, %r9; jle .p1_c; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
.p1_c:  cmpq %r11, %r10; jle .p1_d; movq %r10, %rax; movq %r11, %r10; movq %rax, %r11
.p1_d:  cmpq %r12, %r11; jle .p1_e; movq %r11, %rax; movq %r12, %r11; movq %rax, %r12
.p1_e:  cmpq %r13, %r12; jle .p1_f; movq %r12, %rax; movq %r13, %r12; movq %rax, %r13
.p1_f:  cmpq %r14, %r13; jle .p1_g; movq %r13, %rax; movq %r14, %r13; movq %rax, %r14
.p1_g:  cmpq %r15, %r14; jle .p2; movq %r14, %rax; movq %r15, %r14; movq %rax, %r15
    
    # Pass 2
.p2:    cmpq %r9, %r8; jle .p2_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p2_b:  cmpq %r10, %r9; jle .p2_c; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
.p2_c:  cmpq %r11, %r10; jle .p2_d; movq %r10, %rax; movq %r11, %r10; movq %rax, %r11
.p2_d:  cmpq %r12, %r11; jle .p2_e; movq %r11, %rax; movq %r12, %r11; movq %rax, %r12
.p2_e:  cmpq %r13, %r12; jle .p2_f; movq %r12, %rax; movq %r13, %r12; movq %rax, %r13
.p2_f:  cmpq %r14, %r13; jle .p3; movq %r13, %rax; movq %r14, %r13; movq %rax, %r14
    
    # Pass 3
.p3:    cmpq %r9, %r8; jle .p3_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p3_b:  cmpq %r10, %r9; jle .p3_c; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
.p3_c:  cmpq %r11, %r10; jle .p3_d; movq %r10, %rax; movq %r11, %r10; movq %rax, %r11
.p3_d:  cmpq %r12, %r11; jle .p3_e; movq %r11, %rax; movq %r12, %r11; movq %rax, %r12
.p3_e:  cmpq %r13, %r12; jle .p4; movq %r12, %rax; movq %r13, %r12; movq %rax, %r13
    
    # Pass 4
.p4:    cmpq %r9, %r8; jle .p4_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p4_b:  cmpq %r10, %r9; jle .p4_c; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
.p4_c:  cmpq %r11, %r10; jle .p4_d; movq %r10, %rax; movq %r11, %r10; movq %rax, %r11
.p4_d:  cmpq %r12, %r11; jle .p5; movq %r11, %rax; movq %r12, %r11; movq %rax, %r12
    
    # Pass 5
.p5:    cmpq %r9, %r8; jle .p5_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p5_b:  cmpq %r10, %r9; jle .p5_c; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
.p5_c:  cmpq %r11, %r10; jle .p6; movq %r10, %rax; movq %r11, %r10; movq %rax, %r11
    
    # Pass 6
.p6:    cmpq %r9, %r8; jle .p6_b; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
.p6_b:  cmpq %r10, %r9; jle .p7; movq %r9, %rax; movq %r10, %r9; movq %rax, %r10
    
    # Pass 7
.p7:    cmpq %r9, %r8; jle .store; movq %r8, %rax; movq %r9, %r8; movq %rax, %r9
    
    # Store sorted values back
.store:
    movq %r8, (%rsi, %rdx)
    movq %r9, 8(%rsi, %rdx)
    movq %r10, 16(%rsi, %rdx)
    movq %r11, 24(%rsi, %rdx)
    movq %r12, 32(%rsi, %rdx)
    movq %r13, 40(%rsi, %rdx)
    movq %r14, 48(%rsi, %rdx)
    movq %r15, 56(%rsi, %rdx)
    
    incq %rcx
    jmp .loop_groups
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

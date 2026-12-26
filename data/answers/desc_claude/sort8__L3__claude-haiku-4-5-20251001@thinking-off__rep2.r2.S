.globl sort8
.text
sort8:
    push    %rbx
    push    %r12
    push    %r13
    
    test    %rdi, %rdi
    jle     .done
    
    xor     %rax, %rax        # group index (in elements)
    
.group_loop:
    cmp     %rax, %rdi
    jle     .done
    
    # Calculate byte offset for current group
    mov     %rax, %rcx
    shl     $3, %rcx
    
    # Load 8 values into registers
    mov     (%rsi, %rcx), %r8
    mov     8(%rsi, %rcx), %r9
    mov     16(%rsi, %rcx), %r10
    mov     24(%rsi, %rcx), %r11
    mov     32(%rsi, %rcx), %r12
    mov     40(%rsi, %rcx), %r13
    mov     48(%rsi, %rcx), %rdx
    mov     56(%rsi, %rcx), %rbx
    
    # Bitonic sort network for 8 elements
    # Stage 1: compare (0,4), (1,5), (2,6), (3,7)
    cmp     %r12, %r8
    jle     .s1_1
    xchg    %r8, %r12
.s1_1:
    cmp     %r13, %r9
    jle     .s1_2
    xchg    %r9, %r13
.s1_2:
    cmp     %rdx, %r10
    jle     .s1_3
    xchg    %r10, %rdx
.s1_3:
    cmp     %rbx, %r11
    jle     .s1_4
    xchg    %r11, %rbx
.s1_4:
    
    # Stage 2: compare (0,2), (1,3), (4,6), (5,7)
    cmp     %r10, %r8
    jle     .s2_1
    xchg    %r8, %r10
.s2_1:
    cmp     %r11, %r9
    jle     .s2_2
    xchg    %r9, %r11
.s2_2:
    cmp     %rdx, %r12
    jle     .s2_3
    xchg    %r12, %rdx
.s2_3:
    cmp     %rbx, %r13
    jle     .s2_4
    xchg    %r13, %rbx
.s2_4:
    
    # Stage 3: compare (0,1), (2,3), (4,5), (6,7)
    cmp     %r9, %r8
    jle     .s3_1
    xchg    %r8, %r9
.s3_1:
    cmp     %r11, %r10
    jle     .s3_2
    xchg    %r10, %r11
.s3_2:
    cmp     %r13, %r12
    jle     .s3_3
    xchg    %r12, %r13
.s3_3:
    cmp     %rbx, %rdx
    jle     .s3_4
    xchg    %rdx, %rbx
.s3_4:
    
    # Stage 4: compare (0,2), (1,3), (4,6), (5,7)
    cmp     %r10, %r8
    jle     .s4_1
    xchg    %r8, %r10
.s4_1:
    cmp     %r11, %r9
    jle     .s4_2
    xchg    %r9, %r11
.s4_2:
    cmp     %rdx, %r12
    jle     .s4_3
    xchg    %r12, %rdx
.s4_3:
    cmp     %rbx, %r13
    jle     .s4_4
    xchg    %r13, %rbx
.s4_4:
    
    # Stage 5: compare (1,2), (5,6)
    cmp     %r10, %r9
    jle     .s5_1
    xchg    %r9, %r10
.s5_1:
    cmp     %rdx, %r13
    jle     .s5_2
    xchg    %r13, %rdx
.s5_2:
    
    # Store back
    mov     %r8, (%rsi, %rcx)
    mov     %r9, 8(%rsi, %rcx)
    mov     %r10, 16(%rsi, %rcx)
    mov     %r11, 24(%rsi, %rcx)
    mov     %r12, 32(%rsi, %rcx)
    mov     %r13, 40(%rsi, %rcx)
    mov     %rdx, 48(%rsi, %rcx)
    mov     %rbx, 56(%rsi, %rcx)
    
    add     $8, %rax
    jmp     .group_loop
    
.done:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.globl sort8
.text
sort8:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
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
    mov     48(%rsi, %rcx), %r14
    mov     56(%rsi, %rcx), %r15
    
    # Sorting network for 8 elements (Batcher's bitonic sort)
    # Layer 1: sort pairs
    cmp     %r9, %r8
    jle     .L1_1
    xchg    %r8, %r9
.L1_1:
    cmp     %r11, %r10
    jle     .L1_2
    xchg    %r10, %r11
.L1_2:
    cmp     %r13, %r12
    jle     .L1_3
    xchg    %r12, %r13
.L1_3:
    cmp     %r15, %r14
    jle     .L1_4
    xchg    %r14, %r15
.L1_4:
    
    # Layer 2
    cmp     %r10, %r8
    jle     .L2_1
    xchg    %r8, %r10
.L2_1:
    cmp     %r11, %r9
    jle     .L2_2
    xchg    %r9, %r11
.L2_2:
    cmp     %r14, %r12
    jle     .L2_3
    xchg    %r12, %r14
.L2_3:
    cmp     %r15, %r13
    jle     .L2_4
    xchg    %r13, %r15
.L2_4:
    
    # Layer 3
    cmp     %r9, %r8
    jle     .L3_1
    xchg    %r8, %r9
.L3_1:
    cmp     %r11, %r10
    jle     .L3_2
    xchg    %r10, %r11
.L3_2:
    cmp     %r13, %r12
    jle     .L3_3
    xchg    %r12, %r13
.L3_3:
    cmp     %r15, %r14
    jle     .L3_4
    xchg    %r14, %r15
.L3_4:
    
    # Layer 4
    cmp     %r12, %r8
    jle     .L4_1
    xchg    %r8, %r12
.L4_1:
    cmp     %r13, %r9
    jle     .L4_2
    xchg    %r9, %r13
.L4_2:
    cmp     %r14, %r10
    jle     .L4_3
    xchg    %r10, %r14
.L4_3:
    cmp     %r15, %r11
    jle     .L4_4
    xchg    %r11, %r15
.L4_4:
    
    # Layer 5
    cmp     %r10, %r8
    jle     .L5_1
    xchg    %r8, %r10
.L5_1:
    cmp     %r11, %r9
    jle     .L5_2
    xchg    %r9, %r11
.L5_2:
    cmp     %r14, %r12
    jle     .L5_3
    xchg    %r12, %r14
.L5_3:
    cmp     %r15, %r13
    jle     .L5_4
    xchg    %r13, %r15
.L5_4:
    
    # Layer 6
    cmp     %r9, %r8
    jle     .L6_1
    xchg    %r8, %r9
.L6_1:
    cmp     %r11, %r10
    jle     .L6_2
    xchg    %r10, %r11
.L6_2:
    cmp     %r13, %r12
    jle     .L6_3
    xchg    %r12, %r13
.L6_3:
    cmp     %r15, %r14
    jle     .L6_4
    xchg    %r14, %r15
.L6_4:
    
    # Store back
    mov     %r8, (%rsi, %rcx)
    mov     %r9, 8(%rsi, %rcx)
    mov     %r10, 16(%rsi, %rcx)
    mov     %r11, 24(%rsi, %rcx)
    mov     %r12, 32(%rsi, %rcx)
    mov     %r13, 40(%rsi, %rcx)
    mov     %r14, 48(%rsi, %rcx)
    mov     %r15, 56(%rsi, %rcx)
    
    add     $8, %rax
    jmp     .group_loop
    
.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

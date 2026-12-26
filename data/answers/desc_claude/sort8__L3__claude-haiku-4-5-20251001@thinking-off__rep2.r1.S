.globl sort8
.text
sort8:
    push    %rbx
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
    mov     32(%rsi, %rcx), %rdx
    mov     40(%rsi, %rcx), %rbx
    mov     48(%rsi, %rcx), %r12
    mov     56(%rsi, %rcx), %r15
    
    # Bitonic sort
    # Layer 1
    cmp     %rdx, %r8
    jle     .l1_1
    xchg    %r8, %rdx
.l1_1:
    cmp     %rbx, %r9
    jle     .l1_2
    xchg    %r9, %rbx
.l1_2:
    cmp     %r12, %r10
    jle     .l1_3
    xchg    %r10, %r12
.l1_3:
    cmp     %r15, %r11
    jle     .l1_4
    xchg    %r11, %r15
.l1_4:
    
    # Layer 2
    cmp     %r10, %r8
    jle     .l2_1
    xchg    %r8, %r10
.l2_1:
    cmp     %r11, %r9
    jle     .l2_2
    xchg    %r9, %r11
.l2_2:
    cmp     %r12, %rdx
    jle     .l2_3
    xchg    %rdx, %r12
.l2_3:
    cmp     %r15, %rbx
    jle     .l2_4
    xchg    %rbx, %r15
.l2_4:
    
    # Layer 3
    cmp     %r9, %r8
    jle     .l3_1
    xchg    %r8, %r9
.l3_1:
    cmp     %r11, %r10
    jle     .l3_2
    xchg    %r10, %r11
.l3_2:
    cmp     %rbx, %rdx
    jle     .l3_3
    xchg    %rdx, %rbx
.l3_3:
    cmp     %r15, %r12
    jle     .l3_4
    xchg    %r12, %r15
.l3_4:
    
    # Layer 4
    cmp     %r10, %r8
    jle     .l4_1
    xchg    %r8, %r10
.l4_1:
    cmp     %r11, %r9
    jle     .l4_2
    xchg    %r9, %r11
.l4_2:
    cmp     %r12, %rdx
    jle     .l4_3
    xchg    %rdx, %r12
.l4_3:
    cmp     %r15, %rbx
    jle     .l4_4
    xchg    %rbx, %r15
.l4_4:
    
    # Layer 5
    cmp     %r9, %r8
    jle     .l5_1
    xchg    %r8, %r9
.l5_1:
    cmp     %r11, %r10
    jle     .l5_2
    xchg    %r10, %r11
.l5_2:
    cmp     %rbx, %rdx
    jle     .l5_3
    xchg    %rdx, %rbx
.l5_3:
    cmp     %r15, %r12
    jle     .l5_4
    xchg    %r12, %r15
.l5_4:
    
    # Store back
    mov     %r8, (%rsi, %rcx)
    mov     %r9, 8(%rsi, %rcx)
    mov     %r10, 16(%rsi, %rcx)
    mov     %r11, 24(%rsi, %rcx)
    mov     %rdx, 32(%rsi, %rcx)
    mov     %rbx, 40(%rsi, %rcx)
    mov     %r12, 48(%rsi, %rcx)
    mov     %r15, 56(%rsi, %rcx)
    
    add     $8, %rax
    jmp     .group_loop
    
.done:
    pop     %r15
    pop     %rbx
    ret

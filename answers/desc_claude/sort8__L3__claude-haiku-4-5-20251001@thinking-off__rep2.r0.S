.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    # Sort each consecutive group of 8 elements
    
    test    %rdi, %rdi
    jle     .done
    
    xor     %rax, %rax        # group index (in elements)
    
.group_loop:
    cmp     %rax, %rdi
    jle     .done
    
    # Calculate byte offset for current group
    mov     %rax, %rcx
    shl     $3, %rcx          # multiply by 8 bytes
    
    # Load 8 values into registers
    mov     (%rsi, %rcx), %r8
    mov     8(%rsi, %rcx), %r9
    mov     16(%rsi, %rcx), %r10
    mov     24(%rsi, %rcx), %r11
    mov     32(%rsi, %rcx), %r12
    mov     40(%rsi, %rcx), %r13
    mov     48(%rsi, %rcx), %r14
    mov     56(%rsi, %rcx), %r15
    
    # Bitonic sort network for 8 elements
    # Layer 1: Stride 4
    cmp     %r12, %r8
    jle     .l1s1
    xchg    %r8, %r12
.l1s1:
    cmp     %r13, %r9
    jle     .l1s2
    xchg    %r9, %r13
.l1s2:
    cmp     %r14, %r10
    jle     .l1s3
    xchg    %r10, %r14
.l1s3:
    cmp     %r15, %r11
    jle     .l1s4
    xchg    %r11, %r15
.l1s4:
    
    # Layer 2: Stride 2
    cmp     %r10, %r8
    jle     .l2s1
    xchg    %r8, %r10
.l2s1:
    cmp     %r11, %r9
    jle     .l2s2
    xchg    %r9, %r11
.l2s2:
    cmp     %r14, %r12
    jle     .l2s3
    xchg    %r12, %r14
.l2s3:
    cmp     %r15, %r13
    jle     .l2s4
    xchg    %r13, %r15
.l2s4:
    
    # Layer 3: Stride 1
    cmp     %r9, %r8
    jle     .l3s1
    xchg    %r8, %r9
.l3s1:
    cmp     %r11, %r10
    jle     .l3s2
    xchg    %r10, %r11
.l3s2:
    cmp     %r13, %r12
    jle     .l3s3
    xchg    %r12, %r13
.l3s3:
    cmp     %r15, %r14
    jle     .l3s4
    xchg    %r14, %r15
.l3s4:
    
    # Layer 4: Stride 2
    cmp     %r10, %r8
    jle     .l4s1
    xchg    %r8, %r10
.l4s1:
    cmp     %r11, %r9
    jle     .l4s2
    xchg    %r9, %r11
.l4s2:
    cmp     %r14, %r12
    jle     .l4s3
    xchg    %r12, %r14
.l4s3:
    cmp     %r15, %r13
    jle     .l4s4
    xchg    %r13, %r15
.l4s4:
    
    # Layer 5: Stride 1
    cmp     %r9, %r8
    jle     .l5s1
    xchg    %r8, %r9
.l5s1:
    cmp     %r11, %r10
    jle     .l5s2
    xchg    %r10, %r11
.l5s2:
    cmp     %r13, %r12
    jle     .l5s3
    xchg    %r12, %r13
.l5s3:
    cmp     %r15, %r14
    jle     .l5s4
    xchg    %r14, %r15
.l5s4:
    
    # Store sorted values back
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
    ret

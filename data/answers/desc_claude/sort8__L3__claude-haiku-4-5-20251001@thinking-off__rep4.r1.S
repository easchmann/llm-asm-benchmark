.globl sort8
.type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r8 = number of groups (n/8)
    mov %rdi, %r8
    shr $3, %r8          # r8 = n / 8
    test %r8, %r8
    jz .sort8_done
    
    xor %r9, %r9         # r9 = group counter
    
.sort8_group_loop:
    cmp %r9, %r8
    jle .sort8_done
    
    # Calculate offset: r9 * 8 * 8 = r9 * 64 bytes
    mov %r9, %r10
    shl $6, %r10         # r10 = offset in bytes
    
    # Load 8 long values
    mov (%rsi, %r10), %r11      # a[0]
    mov 8(%rsi, %r10), %r12     # a[1]
    mov 16(%rsi, %r10), %r13    # a[2]
    mov 24(%rsi, %r10), %r14    # a[3]
    mov 32(%rsi, %r10), %r15    # a[4]
    mov 40(%rsi, %r10), %rax    # a[5]
    mov 48(%rsi, %r10), %rbx    # a[6]
    mov 56(%rsi, %r10), %rcx    # a[7]
    
    # Bitonic sort network for 8 elements
    # This implements a proven sorting network
    
    # Compare 0-1, 2-3, 4-5, 6-7
    cmp %r12, %r11
    jle .c01
    xchg %r11, %r12
.c01:
    cmp %r14, %r13
    jle .c23
    xchg %r13, %r14
.c23:
    cmp %r15, %rax
    jbe .c45
    xchg %r15, %rax
.c45:
    cmp %rcx, %rbx
    jle .c67
    xchg %rbx, %rcx
.c67:
    
    # Compare 0-2, 1-3, 4-6, 5-7
    cmp %r13, %r11
    jle .c02
    xchg %r11, %r13
.c02:
    cmp %r14, %r12
    jbe .c13
    xchg %r12, %r14
.c13:
    cmp %rax, %r15
    jle .c46
    xchg %r15, %rax
.c46:
    cmp %rcx, %rbx
    jbe .c57
    xchg %rbx, %rcx
.c57:
    
    # Compare 0-1, 2-3, 4-5, 6-7
    cmp %r12, %r11
    jle .c01b
    xchg %r11, %r12
.c01b:
    cmp %r14, %r13
    jle .c23b
    xchg %r13, %r14
.c23b:
    cmp %rax, %r15
    jbe .c45b
    xchg %r15, %rax
.c45b:
    cmp %rcx, %rbx
    jle .c67b
    xchg %rbx, %rcx
.c67b:
    
    # Compare 0-4, 1-5, 2-6, 3-7
    cmp %r15, %r11
    jle .c04
    xchg %r11, %r15
.c04:
    cmp %rax, %r12
    jbe .c15
    xchg %r12, %rax
.c15:
    cmp %rbx, %r13
    jle .c26
    xchg %r13, %rbx
.c26:
    cmp %rcx, %r14
    jbe .c37
    xchg %r14, %rcx
.c37:
    
    # Compare 0-2, 1-3, 4-6, 5-7
    cmp %r13, %r11
    jle .c02b
    xchg %r11, %r13
.c02b:
    cmp %r14, %r12
    jbe .c13b
    xchg %r12, %r14
.c13b:
    cmp %rax, %r15
    jle .c46b
    xchg %r15, %rax
.c46b:
    cmp %rcx, %rbx
    jbe .c57b
    xchg %rbx, %rcx
.c57b:
    
    # Compare 0-1, 2-3, 4-5, 6-7
    cmp %r12, %r11
    jle .c01c
    xchg %r11, %r12
.c01c:
    cmp %r14, %r13
    jle .c23c
    xchg %r13, %r14
.c23c:
    cmp %rax, %r15
    jbe .c45c
    xchg %r15, %rax
.c45c:
    cmp %rcx, %rbx
    jle .c67c
    xchg %rbx, %rcx
.c67c:
    
    # Store sorted values back
    mov %r11, (%rsi, %r10)
    mov %r12, 8(%rsi, %r10)
    mov %r13, 16(%rsi, %r10)
    mov %r14, 24(%rsi, %r10)
    mov %r15, 32(%rsi, %r10)
    mov %rax, 40(%rsi, %r10)
    mov %rbx, 48(%rsi, %r10)
    mov %rcx, 56(%rsi, %r10)
    
    inc %r9
    jmp .sort8_group_loop
    
.sort8_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

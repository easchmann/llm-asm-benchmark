.intel_syntax noprefix
.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # We need to sort 8-element chunks
    # Number of 8-element chunks = n / 8
    
    test rdi, rdi
    jz .L_done
    
    xor r8, r8          # r8 = chunk counter
    mov r9, rdi
    shr r9, 3           # r9 = n / 8 (number of chunks)
    
.L_chunk_loop:
    cmp r8, r9
    jge .L_done
    
    # Process chunk starting at index r8*8
    mov r10, r8
    shl r10, 3          # r10 = r8 * 8 (byte offset / 8)
    lea r11, [rsi + r10*8]  # r11 = pointer to chunk start
    
    # Load 8 longs into registers
    mov rax, [r11]      # a[0]
    mov rbx, [r11 + 8]  # a[1]
    mov rcx, [r11 + 16] # a[2]
    mov rdx, [r11 + 24] # a[3]
    mov r12, [r11 + 32] # a[4]
    mov r13, [r11 + 40] # a[5]
    mov r14, [r11 + 48] # a[6]
    mov r15, [r11 + 56] # a[7]
    
    # Sorting network for 8 elements
    # We'll use a bitonic sort approach with comparators
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp rax, rbx
    jle .L_s1_01
    xchg rax, rbx
.L_s1_01:
    cmp rcx, rdx
    jle .L_s1_23
    xchg rcx, rdx
.L_s1_23:
    cmp r12, r13
    jle .L_s1_45
    xchg r12, r13
.L_s1_45:
    cmp r14, r15
    jle .L_s1_67
    xchg r14, r15
.L_s1_67:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp rax, rcx
    jle .L_s2_02
    xchg rax, rcx
.L_s2_02:
    cmp rbx, rdx
    jle .L_s2_13
    xchg rbx, rdx
.L_s2_13:
    cmp r12, r14
    jle .L_s2_46
    xchg r12, r14
.L_s2_46:
    cmp r13, r15
    jle .L_s2_57
    xchg r13, r15
.L_s2_57:
    
    # Stage 3: Compare (0,1), (2,3), (4,5), (6,7)
    cmp rax, rbx
    jle .L_s3_01
    xchg rax, rbx
.L_s3_01:
    cmp rcx, rdx
    jle .L_s3_23
    xchg rcx, rdx
.L_s3_23:
    cmp r12, r13
    jle .L_s3_45
    xchg r12, r13
.L_s3_45:
    cmp r14, r15
    jle .L_s3_67
    xchg r14, r15
.L_s3_67:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp rax, r12
    jle .L_s4_04
    xchg rax, r12
.L_s4_04:
    cmp rbx, r13
    jle .L_s4_15
    xchg rbx, r13
.L_s4_15:
    cmp rcx, r14
    jle .L_s4_26
    xchg rcx, r14
.L_s4_26:
    cmp rdx, r15
    jle .L_s4_37
    xchg rdx, r15
.L_s4_37:
    
    # Stage 5: Compare (0,2), (1,3), (4,6), (5,7)
    cmp rax, rcx
    jle .L_s5_02
    xchg rax, rcx
.L_s5_02:
    cmp rbx, rdx
    jle .L_s5_13
    xchg rbx, rdx
.L_s5_13:
    cmp r12, r14
    jle .L_s5_46
    xchg r12, r14
.L_s5_46:
    cmp r13, r15
    jle .L_s5_57
    xchg r13, r15
.L_s5_57:
    
    # Stage 6: Compare (0,1), (2,3), (4,5), (6,7)
    cmp rax, rbx
    jle .L_s6_01
    xchg rax, rbx
.L_s6_01:
    cmp rcx, rdx
    jle .L_s6_23
    xchg rcx, rdx
.L_s6_23:
    cmp r12, r13
    jle .L_s6_45
    xchg r12, r13
.L_s6_45:
    cmp r14, r15
    jle .L_s6_67
    xchg r14, r15
.L_s6_67:
    
    # Store sorted values back
    mov [r11], rax
    mov [r11 + 8], rbx
    mov [r11 + 16], rcx
    mov [r11 + 24], rdx
    mov [r11 + 32], r12
    mov [r11 + 40], r13
    mov [r11 + 48], r14
    mov [r11 + 56], r15
    
    inc r8
    jmp .L_chunk_loop
    
.L_done:
    ret

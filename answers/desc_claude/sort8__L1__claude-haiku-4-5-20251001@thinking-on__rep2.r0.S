.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of longs)
    
    push r12
    push r13
    push r14
    push r15
    
    mov rax, rdi
    shr rax, 3             # rax = n / 8 (number of groups)
    xor rcx, rcx           # rcx = group counter
    
.loop_groups:
    cmp rcx, rax
    jge .done
    
    mov rdx, rcx
    shl rdx, 6             # rdx = group offset (rcx * 64 bytes)
    
    # Load 8 longs into r8-r15
    mov r8, [rsi + rdx]
    mov r9, [rsi + rdx + 8]
    mov r10, [rsi + rdx + 16]
    mov r11, [rsi + rdx + 24]
    mov r12, [rsi + rdx + 32]
    mov r13, [rsi + rdx + 40]
    mov r14, [rsi + rdx + 48]
    mov r15, [rsi + rdx + 56]
    
    # Insertion sort of r8-r15 using rax as temporary
    
    cmp r8, r9
    jle .insert1_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert1_done:
    
    cmp r9, r10
    jle .insert2_a
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert2_a:
    cmp r8, r9
    jle .insert2_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert2_done:
    
    cmp r10, r11
    jle .insert3_a
    mov rax, r10
    mov r10, r11
    mov r11, rax
.insert3_a:
    cmp r9, r10
    jle .insert3_b
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert3_b:
    cmp r8, r9
    jle .insert3_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert3_done:
    
    cmp r11, r12
    jle .insert4_a
    mov rax, r11
    mov r11, r12
    mov r12, rax
.insert4_a:
    cmp r10, r11
    jle .insert4_b
    mov rax, r10
    mov r10, r11
    mov r11, rax
.insert4_b:
    cmp r9, r10
    jle .insert4_c
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert4_c:
    cmp r8, r9
    jle .insert4_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert4_done:
    
    cmp r12, r13
    jle .insert5_a
    mov rax, r12
    mov r12, r13
    mov r13, rax
.insert5_a:
    cmp r11, r12
    jle .insert5_b
    mov rax, r11
    mov r11, r12
    mov r12, rax
.insert5_b:
    cmp r10, r11
    jle .insert5_c
    mov rax, r10
    mov r10, r11
    mov r11, rax
.insert5_c:
    cmp r9, r10
    jle .insert5_d
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert5_d:
    cmp r8, r9
    jle .insert5_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert5_done:
    
    cmp r13, r14
    jle .insert6_a
    mov rax, r13
    mov r13, r14
    mov r14, rax
.insert6_a:
    cmp r12, r13
    jle .insert6_b
    mov rax, r12
    mov r12, r13
    mov r13, rax
.insert6_b:
    cmp r11, r12
    jle .insert6_c
    mov rax, r11
    mov r11, r12
    mov r12, rax
.insert6_c:
    cmp r10, r11
    jle .insert6_d
    mov rax, r10
    mov r10, r11
    mov r11, rax
.insert6_d:
    cmp r9, r10
    jle .insert6_e
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert6_e:
    cmp r8, r9
    jle .insert6_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert6_done:
    
    cmp r14, r15
    jle .insert7_a
    mov rax, r14
    mov r14, r15
    mov r15, rax
.insert7_a:
    cmp r13, r14
    jle .insert7_b
    mov rax, r13
    mov r13, r14
    mov r14, rax
.insert7_b:
    cmp r12, r13
    jle .insert7_c
    mov rax, r12
    mov r12, r13
    mov r13, rax
.insert7_c:
    cmp r11, r12
    jle .insert7_d
    mov rax, r11
    mov r11, r12
    mov r12, rax
.insert7_d:
    cmp r10, r11
    jle .insert7_e
    mov rax, r10
    mov r10, r11
    mov r11, rax
.insert7_e:
    cmp r9, r10
    jle .insert7_f
    mov rax, r9
    mov r9, r10
    mov r10, rax
.insert7_f:
    cmp r8, r9
    jle .insert7_done
    mov rax, r8
    mov r8, r9
    mov r9, rax
.insert7_done:
    
    # Store sorted values back
    mov [rsi + rdx], r8
    mov [rsi + rdx + 8], r9
    mov [rsi + rdx + 16], r10
    mov [rsi + rdx + 24], r11
    mov [rsi + rdx + 32], r12
    mov [rsi + rdx + 40], r13
    mov [rsi + rdx + 48], r14
    mov [rsi + rdx + 56], r15
    
    inc rcx
    jmp .loop_groups
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

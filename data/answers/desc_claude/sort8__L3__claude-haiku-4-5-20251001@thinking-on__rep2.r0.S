.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    test rdi, rdi
    jz .Ldone
    
    xor r8, r8          # group_index = 0
    
.Lgroup_loop:
    cmp r8, rdi
    jge .Ldone
    
    lea r9, [rsi + r8*8]    # r9 = &a[8*group_index]
    
    # Insertion sort 8 elements starting at r9
    mov r10, 1          # i = 1
    
.Li_loop:
    cmp r10, 8
    jge .Li_done
    
    mov rax, [r9 + r10*8]   # key = a[i]
    mov r11, r10            # j = i
    
.Lj_loop:
    test r11, r11           # while j > 0
    jz .Lj_done
    
    mov r12, [r9 + r11*8 - 8]  # a[j-1]
    cmp r12, rax             # if a[j-1] <= key, break
    jle .Lj_done
    
    mov [r9 + r11*8], r12   # a[j] = a[j-1]
    dec r11
    jmp .Lj_loop
    
.Lj_done:
    mov [r9 + r11*8], rax   # a[j] = key
    inc r10
    jmp .Li_loop
    
.Li_done:
    add r8, 8
    jmp .Lgroup_loop
    
.Ldone:
    ret

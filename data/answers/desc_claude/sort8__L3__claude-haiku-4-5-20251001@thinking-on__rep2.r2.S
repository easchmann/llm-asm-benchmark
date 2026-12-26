.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    testq %rdi, %rdi
    jz .Ldone
    
    xorq %r8, %r8          # element_index = 0
    
.Lgroup_loop:
    cmpq %rdi, %r8
    jge .Ldone
    
    leaq (%rsi, %r8, 8), %r9    # r9 = &a[element_index]
    
    # Insertion sort 8 elements starting at r9
    movq $1, %r10          # i = 1
    
.Li_loop:
    cmpq $8, %r10
    jge .Li_done
    
    movq (%r9, %r10, 8), %rax   # key = a[i]
    movq %r10, %r11             # j = i
    
.Lj_loop:
    testq %r11, %r11           # while j > 0
    jz .Lj_done
    
    movq -8(%r9, %r11, 8), %rcx  # a[j-1]
    cmpq %rax, %rcx             # if a[j-1] <= key, break
    jle .Lj_done
    
    movq %rcx, (%r9, %r11, 8)   # a[j] = a[j-1]
    decq %r11
    jmp .Lj_loop
    
.Lj_done:
    movq %rax, (%r9, %r11, 8)   # a[j] = key
    incq %r10
    jmp .Li_loop
    
.Li_done:
    addq $8, %r8
    jmp .Lgroup_loop
    
.Ldone:
    ret

.section .text
.globl lower_bound

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    push r12
    push r13
    
    xor r9, r9              # r9 = i (query index)
    
.Lquery_loop:
    cmp r9, rdx             # if i >= q, done
    jge .Ldone
    
    mov r10, [rcx + r9*8]   # r10 = keys[i]
    
    # Binary search for lower_bound of r10 in sorted[0..n-1]
    xor r11, r11            # r11 = left = 0
    mov r12, rdi            # r12 = right = n
    
.Lbinary_loop:
    cmp r11, r12            # while left < right
    jge .Lbinary_end
    
    mov rax, r11
    add rax, r12
    shr rax, 1              # rax = mid = (left + right) / 2
    
    mov r13, [rsi + rax*8]  # r13 = sorted[mid]
    
    cmp r13, r10            # compare sorted[mid] with key
    jl .Lmove_left          # if sorted[mid] < key, move left
    
    mov r12, rax            # else right = mid
    jmp .Lbinary_loop
    
.Lmove_left:
    lea r11, [rax + 1]      # left = mid + 1
    jmp .Lbinary_loop
    
.Lbinary_end:
    mov [r8 + r9*8], r11    # idx[i] = left (the lower bound)
    inc r9                  # i++
    jmp .Lquery_loop
    
.Ldone:
    pop r13
    pop r12
    ret

.intel_syntax noprefix
.globl lower_bound

lower_bound:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to query keys array)
    # r8 = idx (pointer to output indices array)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # r12 = n
    # r13 = sorted
    # r14 = q
    # r15 = keys
    # rbx will be used for idx
    
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov rbx, r8
    
    # Handle edge case: if q == 0, return immediately
    test r14, r14
    jz .Ldone
    
    # Process each query
    xor r9, r9  # r9 = current query index (t)
    
.Lquery_loop:
    cmp r9, r14
    jge .Ldone
    
    # Get the current key: keys[t]
    mov rax, [r15 + r9*8]
    
    # Perform binary search on sorted array
    # left = 0, right = n
    xor r10, r10  # r10 = left
    mov r11, r12  # r11 = right
    
.Lbinary_search:
    cmp r10, r11
    jge .Lsearch_done
    
    # mid = (left + right) / 2
    mov rax, r10
    add rax, r11
    shr rax, 1  # rax = mid
    
    # Compare sorted[mid] with keys[t]
    mov rcx, [r15 + r9*8]  # rcx = keys[t]
    cmp qword ptr [r13 + rax*8], rcx
    
    jge .Lmid_geq  # if sorted[mid] >= keys[t]
    
    # sorted[mid] < keys[t], search right half
    lea r10, [rax + 1]  # left = mid + 1
    jmp .Lbinary_search
    
.Lmid_geq:
    # sorted[mid] >= keys[t], search left half
    mov r11, rax  # right = mid
    jmp .Lbinary_search
    
.Lsearch_done:
    # r10 now contains the smallest index where sorted[i] >= keys[t]
    # or n if no such element exists
    mov [rbx + r9*8], r10
    
    inc r9
    jmp .Lquery_loop
    
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

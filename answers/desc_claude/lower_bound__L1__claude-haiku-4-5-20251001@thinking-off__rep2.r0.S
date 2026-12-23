.globl lower_bound
.text
lower_bound:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # We'll process each query and perform binary search
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = sorted
    # r14 = q
    # r15 = keys
    # rbx will be used for idx pointer
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = sorted
    mov %rdx, %r14      # r14 = q
    mov %rcx, %r15      # r15 = keys
    mov %r8, %rbx       # rbx = idx
    
    xor %r9, %r9        # r9 = query index t
    
.query_loop:
    cmp %r14, %r9       # if t >= q, we're done
    jge .done
    
    # Binary search for keys[t]
    mov $0, %rax        # left = 0
    mov %r12, %r10      # right = n
    mov (%r15, %r9, 8), %r11  # key = keys[t]
    
.binary_search:
    cmp %r10, %rax      # if left >= right, we found the position
    jge .search_done
    
    # mid = (left + right) / 2
    mov %rax, %rcx
    add %r10, %rcx
    shr $1, %rcx        # rcx = mid
    
    # Load sorted[mid]
    mov (%r13, %rcx, 8), %rdx  # rdx = sorted[mid]
    
    # Compare sorted[mid] with key
    cmp %r11, %rdx      # sorted[mid] vs key
    jge .go_left        # if sorted[mid] >= key, search left
    
    # sorted[mid] < key, so search right
    mov %rcx, %rax
    add $1, %rax        # left = mid + 1
    jmp .binary_search
    
.go_left:
    # sorted[mid] >= key, search left (but mid could be the answer)
    mov %rcx, %r10      # right = mid
    jmp .binary_search
    
.search_done:
    # rax contains the lower bound index
    mov %rax, (%rbx, %r9, 8)    # idx[t] = rax
    
    add $1, %r9         # t++
    jmp .query_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

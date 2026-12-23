/* x86-64 assembly implementation of lower_bound function */
.globl lower_bound
.type lower_bound, @function

lower_bound:
    /* Arguments (System V x86-64 calling convention):
     * rdi = n (number of elements in sorted array)
     * rsi = sorted (pointer to sorted array)
     * rdx = q (number of queries)
     * rcx = keys (pointer to keys array)
     * r8  = idx (pointer to output index array)
     */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save parameters */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = sorted */
    mov %rdx, %r14           /* r14 = q */
    mov %rcx, %r15           /* r15 = keys */
    mov %r8, %rbx            /* rbx = idx */
    
    xor %r10, %r10           /* r10 = query index t = 0 */
    
.query_loop:
    cmp %r10, %r14           /* if t >= q, we're done */
    jge .done
    
    /* Binary search for keys[t] in sorted array */
    mov (%r15, %r10, 8), %rax  /* rax = keys[t] */
    
    xor %r11, %r11           /* r11 = left = 0 */
    mov %r12, %r9            /* r9 = right = n */
    
.binary_search_loop:
    cmp %r11, %r9            /* while left < right */
    jge .binary_search_done
    
    /* mid = (left + right) / 2 */
    mov %r11, %rcx
    add %r9, %rcx
    shr $1, %rcx             /* rcx = mid */
    
    /* Get sorted[mid] */
    mov (%r13, %rcx, 8), %rdx  /* rdx = sorted[mid] */
    
    /* if sorted[mid] < keys[t] */
    cmp %rax, %rdx
    jl .search_right
    
    /* else (sorted[mid] >= keys[t]), search left */
    mov %rcx, %r9            /* right = mid */
    jmp .binary_search_loop
    
.search_right:
    lea 1(%rcx), %r11        /* left = mid + 1 */
    jmp .binary_search_loop
    
.binary_search_done:
    /* Store result: idx[t] = left */
    mov %r11, (%rbx, %r10, 8)
    
    inc %r10                 /* t++ */
    jmp .query_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

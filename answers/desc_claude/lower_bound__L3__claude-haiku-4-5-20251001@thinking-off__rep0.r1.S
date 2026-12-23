.globl lower_bound

.text
lower_bound:
    /* Arguments (System V AMD64 ABI):
     * rdi = n (number of elements in sorted)
     * rsi = sorted (pointer to sorted array)
     * rdx = q (number of keys)
     * rcx = keys (pointer to keys array)
     * r8 = idx (pointer to output array)
     */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n, r13 = sorted, r14 = q, r15 = keys */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    /* r8 already contains idx */
    
    /* Handle edge case: if q == 0, return immediately */
    test %r14, %r14
    jz .Ldone
    
    /* Handle edge case: if n == 0, all results are 0 */
    test %r12, %r12
    jz .Lfill_zeros
    
    /* Main loop: for each key in keys */
    xor %rbx, %rbx        /* rbx = query index (0 to q-1) */
    
.Lquery_loop:
    cmp %rbx, %r14
    jle .Ldone
    
    /* Load current key */
    mov (%r15, %rbx, 8), %rax  /* rax = keys[rbx] */
    
    /* Binary search for lower_bound of rax in sorted[0..n-1] */
    xor %r9, %r9          /* left = 0 */
    mov %r12, %r10        /* right = n */
    
.Lbinary_search:
    cmp %r9, %r10
    jle .Lbs_done
    
    /* mid = (left + right) / 2 */
    mov %r9, %r11
    add %r10, %r11
    shr $1, %r11
    
    /* Compare sorted[mid] with key */
    mov (%r13, %r11, 8), %rcx  /* rcx = sorted[mid], use rcx not r14 */
    cmp %rax, %rcx
    jl .Lbs_right
    
    /* sorted[mid] >= key, search left */
    mov %r11, %r10
    jmp .Lbinary_search
    
.Lbs_right:
    /* sorted[mid] < key, search right */
    lea 1(%r11), %r9
    jmp .Lbinary_search
    
.Lbs_done:
    /* r9 now contains the lower_bound position */
    mov %r9, (%r8, %rbx, 8)  /* idx[rbx] = r9 */
    
    inc %rbx
    jmp .Lquery_loop
    
.Lfill_zeros:
    /* All results are 0 (n=0) */
    xor %rbx, %rbx
    
.Lfill_loop:
    cmp %rbx, %r14
    jge .Ldone
    
    movq $0, (%r8, %rbx, 8)
    inc %rbx
    jmp .Lfill_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* lower_bound: Binary search implementation in x86-64 assembly
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * rdi = n (number of elements in sorted)
 * rsi = sorted (pointer to sorted array)
 * rdx = q (number of queries)
 * rcx = keys (pointer to keys array)
 * r8 = idx (pointer to output array)
 */

.globl lower_bound
.text
lower_bound:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12       /* r12 = n */
    mov %rsi, %r13      /* r13 = sorted */
    mov %rdx, %r14      /* r14 = q */
    mov %rcx, %r15      /* r15 = keys */
    mov %r8, %r10       /* r10 = idx */
    
    /* Check if q <= 0 */
    cmp $0, %r14
    jle .done
    
    /* Initialize query loop counter */
    xor %r11, %r11      /* r11 = t (query index) */
    
.query_loop:
    cmp %r14, %r11
    jge .done
    
    /* Get current key: keys[t] */
    mov (%r15, %r11, 8), %rax  /* rax = keys[t] */
    
    /* Binary search for this key */
    xor %rbx, %rbx      /* rbx = lo = 0 */
    mov %r12, %rcx      /* rcx = hi = n */
    
.search_loop:
    cmp %rcx, %rbx
    jge .search_done
    
    /* Calculate mid = lo + (hi - lo) / 2 */
    mov %rcx, %rdx
    sub %rbx, %rdx      /* rdx = hi - lo */
    shr $1, %rdx        /* rdx = (hi - lo) / 2 */
    add %rbx, %rdx      /* rdx = lo + (hi - lo) / 2 = mid */
    
    /* Load sorted[mid] */
    mov (%r13, %rdx, 8), %r9  /* r9 = sorted[mid] */
    
    /* Compare sorted[mid] < keys[t] */
    cmp %rax, %r9
    jge .mid_geq        /* if sorted[mid] >= keys[t], jump */
    
    /* sorted[mid] < keys[t], so lo = mid + 1 */
    mov %rdx, %rbx
    add $1, %rbx
    jmp .search_loop
    
.mid_geq:
    /* sorted[mid] >= keys[t], so hi = mid */
    mov %rdx, %rcx
    jmp .search_loop
    
.search_done:
    /* Store result: idx[t] = lo (which is in rbx) */
    mov %rbx, (%r10, %r11, 8)
    
    /* Move to next query */
    add $1, %r11
    jmp .query_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

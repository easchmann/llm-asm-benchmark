.globl lower_bound

/* 
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8 = idx
 * 
 * For each key in keys, find the minimum index i in [0, n] where:
 *   i = n or sorted[i] >= keys[t]
 */

lower_bound:
    push %rbx
    push %r12
    push %r13
    
    /* Handle edge case: q = 0 */
    test %rdx, %rdx
    jz .done
    
    /* Handle edge case: n = 0 */
    test %rdi, %rdi
    jz .all_zero
    
    /* Initialize loop counter for q */
    xor %r9, %r9        /* t = 0 (query index) */
    
.query_loop:
    cmp %r9, %rdx
    jge .done
    
    /* Load current key: keys[t] */
    mov (%rcx, %r9, 8), %r10
    
    /* Binary search in sorted array for this key */
    xor %r11, %r11      /* left = 0 */
    mov %rdi, %r12      /* right = n */
    
.binary_search:
    cmp %r11, %r12
    jle .binary_search_done
    
    /* mid = (left + right) / 2 */
    mov %r11, %r13
    add %r12, %r13
    shr $1, %r13
    
    /* Load sorted[mid] */
    mov (%rsi, %r13, 8), %rax
    
    /* Compare sorted[mid] with key */
    cmp %r10, %rax
    jl .mid_less
    
    /* sorted[mid] >= key, search left half (including mid) */
    mov %r13, %r12
    jmp .binary_search
    
.mid_less:
    /* sorted[mid] < key, search right half */
    lea 1(%r13), %r11
    jmp .binary_search
    
.binary_search_done:
    /* r11 now contains the result index for this query */
    mov %r11, (%r8, %r9, 8)
    
    /* Move to next query */
    inc %r9
    jmp .query_loop
    
.all_zero:
    /* n = 0, all results are 0 */
    xor %r9, %r9
.zero_loop:
    cmp %r9, %rdx
    jge .done
    movq $0, (%r8, %r9, 8)
    inc %r9
    jmp .zero_loop
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    ret

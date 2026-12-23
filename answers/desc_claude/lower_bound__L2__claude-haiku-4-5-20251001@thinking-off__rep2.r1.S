.section .text
.globl lower_bound

/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * rdi = n (number of elements in sorted array)
 * rsi = sorted (pointer to sorted array)
 * rdx = q (number of queries)
 * rcx = keys (pointer to keys array)
 * r8 = idx (pointer to output array)
 */

lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    
    /* Handle q = 0 case (no queries) */
    testq %rdx, %rdx
    jz .done
    
    /* r9 = loop counter for queries */
    xorq %r9, %r9
    
.query_loop:
    cmpq %rdx, %r9
    jge .done
    
    /* Get current key value */
    movq (%rcx, %r9, 8), %r10  /* r10 = keys[r9] */
    
    /* Binary search: find minimum i where sorted[i] >= keys[r9] */
    xorq %r11, %r11            /* left = 0 */
    movq %rdi, %r12            /* right = n */
    
.binary_search_loop:
    cmpq %r12, %r11
    jge .binary_search_done
    
    /* mid = (left + right) / 2 */
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13              /* r13 = mid */
    
    /* Load sorted[mid] */
    movq (%rsi, %r13, 8), %r14 /* r14 = sorted[mid] */
    
    /* Compare sorted[mid] with keys[r9] */
    cmpq %r10, %r14
    jl .search_right            /* if sorted[mid] < key, go right */
    
    /* sorted[mid] >= key, go left */
    movq %r13, %r12            /* right = mid */
    jmp .binary_search_loop
    
.search_right:
    /* sorted[mid] < key, go right */
    leaq 1(%r13), %r11         /* left = mid + 1 */
    jmp .binary_search_loop
    
.binary_search_done:
    /* r11 now contains the lower_bound index */
    movq %r11, (%r8, %r9, 8)   /* idx[r9] = r11 */
    
    /* Move to next query */
    incq %r9
    jmp .query_loop
    
.done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    retq

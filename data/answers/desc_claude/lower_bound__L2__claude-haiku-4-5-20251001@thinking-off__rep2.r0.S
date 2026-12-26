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
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    
    /* Handle q = 0 case (no queries) */
    test rdx, rdx
    jz .done
    
    /* r9 = loop counter for queries */
    xor r9, xq
    
.query_loop:
    cmp r9, rdx
    jge .done
    
    /* Get current key value */
    mov r10, [rcx + r9*8]  /* r10 = keys[r9] */
    
    /* Binary search: find minimum i where sorted[i] >= keys[r9] */
    xor r11, r11           /* left = 0 */
    mov r12, rdi           /* right = n */
    
.binary_search_loop:
    cmp r11, r12
    jge .binary_search_done
    
    /* mid = (left + right) / 2 */
    mov r13, r11
    add r13, r12
    shr r13, 1             /* r13 = mid */
    
    /* Load sorted[mid] */
    mov r14, [rsi + r13*8] /* r14 = sorted[mid] */
    
    /* Compare sorted[mid] with keys[r9] */
    cmp r14, r10
    jl .search_right        /* if sorted[mid] < key, go right */
    
    /* sorted[mid] >= key, go left */
    mov r12, r13           /* right = mid */
    jmp .binary_search_loop
    
.search_right:
    /* sorted[mid] < key, go right */
    lea r11, [r13 + 1]     /* left = mid + 1 */
    jmp .binary_search_loop
    
.binary_search_done:
    /* r11 now contains the lower_bound index */
    mov [r8 + r9*8], r11   /* idx[r9] = r11 */
    
    /* Move to next query */
    inc r9
    jmp .query_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

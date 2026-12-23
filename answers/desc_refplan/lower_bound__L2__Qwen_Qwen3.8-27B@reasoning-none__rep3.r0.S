    .section .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* 
     * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
     * 
     * System V x86-64:
     * rdi = n
     * rsi = sorted
     * rdx = q
     * rcx = keys
     * r8  = idx
     */

    /* Save callee-saved registers we will use */
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    mov     rbp, rsp

    /* Set up pointers and counters */
    /* r12 = sorted pointer */
    /* r13 = keys pointer */
    /* r14 = idx pointer */
    /* r15 = n */
    mov     r12, rsi        /* sorted */
    mov     r13, rcx        /* keys */
    mov     r14, r8         /* idx */
    mov     r15, rdi        /* n */
    
    /* rdx = q (number of keys to process) */
    /* We'll use rdx as the loop counter */
    test    rdx, rdx
    jle     .Ldone

.Lkey_loop:
    /* r13 points to current key */
    /* r14 points to where we store result */
    /* r12 = sorted, r15 = n */
    
    /* Load the key */
    mov     rax, [r13]      /* rax = key */
    
    /* Binary search for lower_bound of key in sorted[0..n-1] */
    /* We want the smallest index i such that sorted[i] >= key */
    /* lo = 0, hi = n */
    xor     r9, r9          /* r9 = lo = 0 */
    mov     r10, r15        /* r10 = hi = n */

.Lsearch_loop:
    /* while lo < hi */
    cmp     r9, r10
    jge     .Lsearch_done
    
    /* mid = (lo + hi) / 2, using unsigned shift */
    add     r9, r10
    shr     r9, 1           /* r9 = mid */
    
    /* Load sorted[mid] */
    mov     r11, r12
    mov     rax, [r11 + r9*8]   /* rax = sorted[mid] */
    
    /* if sorted[mid] < key, then lo = mid + 1 */
    /* else hi = mid */
    cmp     rax, [r13]      /* compare sorted[mid] with key */
    jl      .Lgo_right
    /* sorted[mid] >= key, so hi = mid */
    mov     r10, r9
    jmp     .Lsearch_loop

.Lgo_right:
    /* sorted[mid] < key, so lo = mid + 1 */
    mov     r10, r9
    add     r10, 1
    mov     r9, r10
    jmp     .Lsearch_loop

.Lsearch_done:
    /* r9 = lo = lower_bound index */
    mov     [r14], r9
    
    /* Advance pointers */
    add     r13, 8
    add     r14, 8
    dec     rdx
    jnz     .Lkey_loop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret

    .size lower_bound, .-lower_bound

.section .text
.globl lower_bound

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8 = idx
 *
 * For each key in keys[0..q-1], find the minimum index i in [0, n]
 * such that i = n or sorted[i] >= keys[t]
 */

lower_bound:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = sorted */
    mov %rdx, %r14        /* r14 = q */
    mov %rcx, %r15        /* r15 = keys */
    mov %r8, %rbx         /* rbx = idx */
    
    /* Process each query */
    xor %r9, %r9          /* r9 = current query index (t) */
    
.query_loop:
    cmp %r14, %r9
    jge .done
    
    /* Get current key */
    mov (%r15, %r9, 8), %r10  /* r10 = keys[t] */
    
    /* Binary search for lower_bound */
    xor %rax, %rax        /* left = 0 */
    mov %r12, %r11        /* right = n */
    
.binary_search:
    cmp %r11, %rax
    jge .search_done
    
    /* mid = (left + right) / 2 */
    mov %rax, %rcx
    add %r11, %rcx
    shr $1, %rcx
    
    /* Load sorted[mid] */
    mov (%r13, %rcx, 8), %rdx  /* rdx = sorted[mid] */
    
    /* Compare sorted[mid] with key */
    cmp %r10, %rdx
    jge .move_right        /* if sorted[mid] >= key, search left */
    
    /* sorted[mid] < key, search right */
    lea 1(%rcx), %rax      /* left = mid + 1 */
    jmp .binary_search
    
.move_right:
    /* sorted[mid] >= key, search left (or this is the answer) */
    mov %rcx, %r11         /* right = mid */
    jmp .binary_search
    
.search_done:
    /* rax now contains the lower_bound index */
    mov %rax, (%rbx, %r9, 8)   /* idx[t] = rax */
    
    /* Move to next query */
    inc %r9
    jmp .query_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

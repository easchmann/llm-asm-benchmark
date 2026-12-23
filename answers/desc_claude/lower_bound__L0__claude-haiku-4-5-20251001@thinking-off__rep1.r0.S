.globl lower_bound
.type lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * Parameters (System V AMD64 ABI):
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8 = idx
 */

lower_bound:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n
     * r13 = sorted
     * r14 = q
     * r15 = keys
     * rbx = idx
     */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    /* Handle edge case: q == 0 */
    cmp $0, %r14
    je .Lend
    
    /* t = 0 */
    xor %r9, %r9
    
.Louter_loop:
    /* while (t < q) */
    cmp %r9, %r14
    jle .Lend
    
    /* lo = 0 */
    xor %r10, %r10
    
    /* hi = n */
    mov %r12, %r11
    
    /* keys[t] */
    mov (%r15, %r9, 8), %rax
    
.Linner_loop:
    /* while (lo < hi) */
    cmp %r11, %r10
    jge .Linner_end
    
    /* mid = lo + (hi - lo) / 2 */
    mov %r11, %rcx
    sub %r10, %rcx
    shr $1, %rcx
    add %r10, %rcx
    
    /* sorted[mid] */
    mov (%r13, %rcx, 8), %rdx
    
    /* if (sorted[mid] < keys[t]) */
    cmp %rax, %rdx
    jge .Lelse_branch
    
    /* lo = mid + 1 */
    mov %rcx, %r10
    add $1, %r10
    jmp .Linner_loop
    
.Lelse_branch:
    /* hi = mid */
    mov %rcx, %r11
    jmp .Linner_loop
    
.Linner_end:
    /* idx[t] = lo */
    mov %r10, (%rbx, %r9, 8)
    
    /* t++ */
    add $1, %r9
    jmp .Louter_loop
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

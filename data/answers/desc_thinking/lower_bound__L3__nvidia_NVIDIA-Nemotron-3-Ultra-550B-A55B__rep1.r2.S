.section .text
.align 16
.globl lower_bound
.type lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * System V AMD64 calling convention:
 *   RDI = n
 *   RSI = sorted
 *   RDX = q
 *   RCX = keys
 *   R8  = idx
 */
lower_bound:
    /* Save callee-saved registers */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* Copy arguments to callee-saved registers for the outer loop */
    mov     %rdi, %r14        /* n */
    mov     %rsi, %r13        /* sorted */
    mov     %rdx, %r12        /* q */
    mov     %rcx, %r11        /* keys */
    mov     %r8,  %r10        /* idx */

    xor     %r9, %r9          /* i = 0 (loop index over keys) */

.Lloop_keys:
    cmp     %r9, %r12
    jge     .Ldone            /* if i >= q, finish */

    /* Load current key */
    mov     (%r11,%r9,8), %rax    /* key = keys[i] */

    /* Binary search for lower bound of key in sorted[0..n-1] */
    xor     %rbx, %rbx            /* low = 0 */
    mov     %r14, %rcx            /* high = n */

    /* Prefetch the first cache line of sorted array for next key */
    prefetcht0 (%r13)

.Lbinsearch:
    cmp     %rbx, %rcx
    jge     .Lbinsearch_done      /* while low < high */

    mov     %rbx, %rdx
    add     %rcx, %rdx
    shr     %rdx                  /* mid = (low + high) / 2 */

    mov     (%r13,%rdx,8), %r8    /* val = sorted[mid] */
    
    /* Compare val with key: if val < key -> low = mid + 1 else high = mid */
    cmp     %r8, %rax             /* val - key (sets flags for val < key) */
    lea     1(%rdx), %rsi         /* mid + 1 */
    
    cmovl   %rsi, %rbx            /* if val < key (signed less), low = mid + 1 */
    cmovge  %rdx, %rcx            /* if val >= key, high = mid */

    jmp     .Lbinsearch

.Lbinsearch_done:
    /* Store result (low) into idx[i] */
    mov     %rbx, (%r10,%r9,8)

    inc     %r9
    jmp     .Lloop_keys

.Ldone:
    /* Restore callee-saved registers */
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size lower_bound, .-lower_bound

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
    /* Save callee-saved registers we will use */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* Move arguments to non-volatile registers for the outer loop */
    mov     %rdi, %r14        /* n */
    mov     %rsi, %r13        /* sorted */
    mov     %rdx, %r10        /* q */
    mov     %rcx, %r11        /* keys */
    mov     %r8,  %r12        /* idx */

    xor     %r9, %r9          /* i = 0 (loop index over keys) */

.Lloop_keys:
    cmp     %r9, %r10
    jge     .Ldone            /* if i >= q, finish */

    /* Load current key */
    mov     (%r11,%r9,8), %rax    /* key = keys[i] */

    /* Binary search for lower bound of key in sorted[0..n-1] */
    xor     %rbx, %rbx            /* low = 0 */
    mov     %r14, %rcx            /* high = n */

.Lbinsearch:
    cmp     %rbx, %rcx
    jge     .Lbinsearch_done      /* while low < high */

    mov     %rbx, %rdx
    add     %rcx, %rdx
    shr     %rdx                  /* mid = (low + high) / 2 */

    mov     (%r13,%rdx,8), %r8    /* val = sorted[mid] */
    cmp     %rax, %r8             /* compare key with val */
    lea     1(%rdx), %rsi         /* mid + 1 (temporary) */

    /* if val < key: low = mid + 1 else high = mid */
    cmovl   %rsi, %rbx
    cmovge  %rdx, %rcx

    jmp     .Lbinsearch

.Lbinsearch_done:
    /* Store result (low) into idx[i] */
    mov     %rbx, (%r12,%r9,8)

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

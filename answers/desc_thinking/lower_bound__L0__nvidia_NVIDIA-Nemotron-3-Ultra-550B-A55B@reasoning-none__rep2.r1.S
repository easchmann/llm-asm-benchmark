.text
.align 16
.globl lower_bound
.type lower_bound,@function
lower_bound:
    /* ---------- prologue: save callee-saved registers ---------- */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------- argument copy into callee-saved registers ---------- */
    mov     %rdi, %r12            /* r12 = n  */
    mov     %rsi, %r13            /* r13 = sorted */
    mov     %rdx, %r14            /* r14 = q  */
    mov     %rcx, %r15            /* r15 = keys */
    mov     %r8,  %rbx            /* rbx = idx  */

    test    %r14, %r14
    jle     .Ldone                /* q == 0 (not possible per spec, but safe) */

    /* ---------- outer loop over keys ---------- */
    xor     %rbp, %rbp            /* rbp = t = 0 */
    .align 16
.Louter:
    mov     (%r15,%rbp,8), %rax   /* rax = keys[t] */

    /* binary search for rax in sorted[0 … n-1] */
    xor     %rdi, %rdi            /* lo = 0 */
    mov     %r12, %rsi            /* hi = n */
    .align 16
.Linner:
    cmp     %rdi, %rsi
    jle     .Lfound               /* lo >= hi  → done */

    /* mid = lo + (hi - lo) / 2   */
    mov     %rsi, %rdx
    sub     %rdi, %rdx            /* rdx = hi - lo */
    shr     %rdx                  /* rdx = (hi - lo) / 2 */
    add     %rdi, %rdx            /* rdx = mid */

    mov     (%r13,%rdx,8), %rcx   /* rcx = sorted[mid] */
    cmp     %rax, %rcx
    jl      .Lgo_right            /* sorted[mid] < key  → lo = mid + 1 */

    /* else hi = mid */
    mov     %rdx, %rsi
    jmp     .Linner

.Lgo_right:
    lea     1(%rdx), %rdi         /* lo = mid + 1 */
    jmp     .Linner

.Lfound:
    /* store result */
    mov     %rdi, (%rbx,%rbp,8)   /* idx[t] = lo */

    inc     %rbp
    cmp     %r14, %rbp
    jl      .Louter               /* next key */

.Ldone:
    /* ---------- epilogue: restore callee-saved registers ---------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size lower_bound, .-lower_bound

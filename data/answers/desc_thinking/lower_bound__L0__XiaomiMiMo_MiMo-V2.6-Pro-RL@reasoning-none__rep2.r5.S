    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    /* Prologue */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* n */
    mov     %rsi, %r13              /* sorted */
    mov     %rdx, %r14              /* q */
    mov     %rcx, %r15              /* keys */
    mov     %r8,  %rbp              /* idx */

    xor     %ebx, %ebx              /* t = 0 */

.Louter_loop:
    cmp     %r14, %rbx
    jge     .Ldone

    mov     (%r15, %rbx, 8), %r9    /* r9 = keys[t] */

    xor     %r10d, %r10d            /* lo = 0 */
    mov     %r12, %r11              /* hi = n */

.Lwhile_loop:
    cmp     %r11, %r10
    jge     .Lwrite_idx

    /* mid = lo + (hi - lo) / 2 */
    mov     %r11, %rax
    sub     %r10, %rax
    shr     $1, %rax
    add     %r10, %rax              /* rax = mid */
    mov     %rax, %rcx              /* rcx = mid (keep) */

    mov     (%r13, %rax, 8), %rax   /* rax = sorted[mid] */
    cmp     %r9, %rax
    jge     .Lhi_branch

    lea     1(%rcx), %r10           /* lo = mid + 1 */
    jmp     .Lwhile_loop

.Lhi_branch:
    mov     %rcx, %r11              /* hi = mid */
    jmp     .Lwhile_loop

.Lwrite_idx:
    mov     %r10, (%rbp, %rbx, 8)   /* idx[t] = lo */
    inc     %rbx
    jmp     .Louter_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size lower_bound, .-lower_bound

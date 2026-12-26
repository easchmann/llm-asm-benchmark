/* Sort each group of 8 consecutive 64-bit integers in ascending order */
.globl sort8
.type sort8, @function

.text
sort8:
    /* Save callee-saved registers */
    push  rbp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8                /* Align stack */

    /* rdi = n, rsi = array pointer */
    mov   r8, rdi               /* n */
    mov   r9, rsi               /* pointer to array */
    
    /* Number of groups = n / 8 */
    mov   rax, r8
    shr   rax, 3                /* rax = n/8 */
    test  rax, rax
    jz    .Ldone                /* if no groups, exit */

    /* rcx = group counter (0 to num_groups-1) */
    xor   rcx, rcx

.Lgroup_loop:
    /* Base pointer for this group: r9 + rcx*64 */
    mov   r10, rcx
    shl   r10, 6                /* r10 = rcx * 64 */
    lea   r11, [r9 + r10]       /* r11 = base of current group */

    /* Insertion sort for 8 elements */
    /* for i = 1 to 7 */
    mov   ebx, 1                /* i = 1 */

.Louter_loop:
    /* Save current element value */
    mov   r12, [r11 + rbx*8]    /* key = a[i] */
    
    /* j = i-1 */
    mov   r13, rbx
    dec   r13                    /* j = i-1 */

.Linner_loop:
    /* Check: if j >= 0 and a[j] > key */
    test  r13, r13
    js    .Lplace_key            /* if j < 0, done */

    mov   r14, [r11 + r13*8]     /* a[j] */
    cmp   r14, r12
    jle   .Lplace_key            /* if a[j] <= key, done */

    /* Shift a[j] to a[j+1] */
    mov   [r11 + r13*8 + 8], r14
    
    /* j-- */
    dec   r13
    jmp   .Linner_loop

.Lplace_key:
    /* a[j+1] = key */
    inc   r13
    mov   [r11 + r13*8], r12

    /* i++ */
    inc   rbx
    cmp   rbx, 8
    jne   .Louter_loop

    /* Next group */
    inc   rcx
    cmp   rcx, rax
    jne   .Lgroup_loop

.Ldone:
    /* Restore callee-saved registers */
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

.size sort8, .-sort8

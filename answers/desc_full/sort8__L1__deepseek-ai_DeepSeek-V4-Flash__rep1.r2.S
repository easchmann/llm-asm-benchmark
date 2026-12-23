/* Sort each group of 8 consecutive 64-bit integers in ascending order */
.globl sort8
.type sort8, @function

.text
sort8:
    /* Save callee-saved registers */
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $8, %rsp                /* Align stack to 16 bytes */

    /* rdi = n, rsi = array pointer */
    movq   %rdi, %r8               /* n */
    movq   %rsi, %r9               /* pointer to array */

    /* Number of groups = n / 8 */
    movq   %r8, %rax
    shrq   $3, %rax                /* rax = n/8 */
    testq  %rax, %rax
    jz     .Ldone                  /* if no groups, exit */

    /* rcx = group counter (0 to num_groups-1) */
    xorq   %rcx, %rcx

.Lgroup_loop:
    /* Base pointer for this group: r9 + rcx*64 */
    movq   %rcx, %r10
    shlq   $6, %r10                /* r10 = rcx * 64 */
    leaq   (%r9, %r10), %r11       /* r11 = base of current group */

    /* Insertion sort for 8 elements */
    /* for i = 1 to 7 */
    movl   $1, %ebx                /* i = 1 */

.Louter_loop:
    /* Save current element value */
    movq   (%r11, %rbx, 8), %r12   /* key = a[i] */

    /* j = i-1 */
    movq   %rbx, %r13
    decq   %r13                    /* j = i-1 */

.Linner_loop:
    /* Check: if j >= 0 and a[j] > key */
    testq  %r13, %r13
    js     .Lplace_key             /* if j < 0, done */

    movq   (%r11, %r13, 8), %r14   /* a[j] */
    cmpq   %r12, %r14
    jle    .Lplace_key             /* if a[j] <= key, done */

    /* Shift a[j] to a[j+1] */
    movq   %r14, 8(%r11, %r13, 8)

    /* j-- */
    decq   %r13
    jmp    .Linner_loop

.Lplace_key:
    /* a[j+1] = key */
    incq   %r13
    movq   %r12, (%r11, %r13, 8)

    /* i++ */
    incl   %ebx
    cmpl   $8, %ebx
    jne    .Louter_loop

    /* Next group */
    incq   %rcx
    cmpq   %rax, %rcx
    jne    .Lgroup_loop

.Ldone:
    /* Restore callee-saved registers */
    addq   $8, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.size sort8, .-sort8

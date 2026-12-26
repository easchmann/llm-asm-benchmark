.text
.globl sort8
.type sort8, @function

sort8:
    /* %rdi = n (number of elements), %rsi = a (pointer to array) */
    /* n is a positive multiple of 8 */

    /* Convert element count to group count (n / 8) */
    mov     %rdi, %r9
    shr     $3, %r9               /* %r9 = number of groups */
    test    %r9, %r9
    jz      .Lreturn              /* no groups (should not happen per spec) */

.Lgroup_loop:
    /* Process one group of 8 elements starting at %rsi */
    /* Insertion sort: for i = 1 to 7 */
    mov     $1, %rcx              /* i = 1 */

.Louter_loop:
    /* key = a[i] */
    mov     (%rsi, %rcx, 8), %rax  /* %rax = key (element to insert) */

    /* j = i - 1 */
    mov     %rcx, %rdx
    dec     %rdx                  /* %rdx = j */

.Linner_loop:
    /* while j >= 0 */
    test    %rdx, %rdx
    js      .Linsert              /* j < 0, exit inner loop */

    /* if a[j] <= key, exit inner loop */
    mov     (%rsi, %rdx, 8), %r8   /* %r8 = a[j] */
    cmp     %rax, %r8             /* signed comparison: a[j] - key */
    jle     .Linsert              /* break if a[j] <= key */

    /* a[j+1] = a[j] */
    mov     %r8, 8(%rsi, %rdx, 8)

    /* j = j - 1 */
    dec     %rdx
    jmp     .Linner_loop

.Linsert:
    /* a[j+1] = key */
    mov     %rax, 8(%rsi, %rdx, 8)

    /* Next i */
    inc     %rcx
    cmp     $8, %rcx
    jne     .Louter_loop

    /* Advance to next group (8 elements * 8 bytes = 64 bytes) */
    add     $64, %rsi
    dec     %r9                   /* decrement group count */
    jnz     .Lgroup_loop

.Lreturn:
    ret

.size sort8, .-sort8

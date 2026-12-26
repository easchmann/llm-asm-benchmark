.text
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements), rsi = a (pointer to array) */
    /* n is a positive multiple of 8 */

    /* Convert element count to group count (n / 8) */
    mov     rax, rdi
    shr     rax, 3              /* rax = number of groups */
    test    rax, rax
    jz      .Lreturn            /* no groups (should not happen per spec) */

.Lgroup_loop:
    /* Process one group of 8 elements starting at rsi */
    /* Insertion sort: for i = 1 to 7 */
    mov     rcx, 1              /* i = 1 */

.Louter_loop:
    /* key = a[i] */
    mov     rax, [rsi + rcx*8]  /* rax = key (element to insert) */

    /* j = i - 1 */
    mov     rdx, rcx
    dec     rdx                 /* rdx = j */

.Linner_loop:
    /* while j >= 0 */
    test    rdx, rdx
    js      .Linsert            /* j < 0, exit inner loop */

    /* if a[j] <= key, exit inner loop */
    mov     r8, [rsi + rdx*8]   /* r8 = a[j] */
    cmp     r8, rax             /* signed comparison */
    jle     .Linsert

    /* a[j+1] = a[j] */
    mov     [rsi + rdx*8 + 8], r8

    /* j = j - 1 */
    dec     rdx
    jmp     .Linner_loop

.Linsert:
    /* a[j+1] = key */
    mov     [rsi + rdx*8 + 8], rax

    /* Next i */
    inc     rcx
    cmp     rcx, 8
    jne     .Louter_loop

    /* Advance to next group (8 elements * 8 bytes = 64 bytes) */
    add     rsi, 64
    dec     rax                 /* decrement group count */
    jnz     .Lgroup_loop

.Lreturn:
    ret

.size sort8, .-sort8

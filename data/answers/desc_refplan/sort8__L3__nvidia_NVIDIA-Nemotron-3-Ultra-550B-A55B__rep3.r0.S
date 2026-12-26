.text
.globl sort8
.type sort8, @function
sort8:
    .cfi_startproc
    /* rdi = n, rsi = a */
    /* Number of groups = n / 8 */
    shr $3, %rdi
    test %rdi, %rdi
    jz 1f                         /* if n == 0, nothing to do */

group_loop:
    /* Insertion sort on 8 elements at %rsi */
    mov $1, %rcx                  /* i = 1 */
2:  /* outer loop over i = 1..7 */
    mov (%rsi, %rcx, 8), %rax     /* key = a[i] */
    lea -1(%rcx), %rdx            /* j = i - 1 */

3:  /* inner loop: while j >= 0 and a[j] > key */
    test %rdx, %rdx
    js 4f                         /* if j < 0, exit inner loop */
    mov (%rsi, %rdx, 8), %r8      /* tmp = a[j] */
    cmp %rax, %r8                 /* compare tmp with key (signed) */
    jle 4f                        /* if tmp <= key, exit inner loop */
    mov %r8, 8(%rsi, %rdx, 8)     /* a[j+1] = a[j] */
    dec %rdx                      /* j-- */
    jmp 3b

4:  /* insert key at a[j+1] */
    mov %rax, 8(%rsi, %rdx, 8)

    inc %rcx                      /* i++ */
    cmp $8, %rcx
    jne 2b                        /* if i < 8, continue outer loop */

    /* Advance to next group */
    add $64, %rsi                 /* 8 elements * 8 bytes = 64 */
    dec %rdi
    jnz group_loop

1:
    ret
    .cfi_endproc
.size sort8, .-sort8

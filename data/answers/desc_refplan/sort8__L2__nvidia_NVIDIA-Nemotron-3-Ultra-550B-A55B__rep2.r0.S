.section .text
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements), rsi = a (pointer) */
    shr     $3, %rdi            /* rdi = n/8 = number of groups */
    test    %rdi, %rdi
    jz      .Lreturn

.Lgroup_loop:
    /* insertion sort the 8 elements at (%rsi) */
    mov     $1, %rcx            /* i = 1 */
.Louter_loop:
    mov     (%rsi, %rcx, 8), %rax   /* key = a[i] */
    lea     -1(%rcx), %rdx          /* j = i-1 */

.Linner_loop:
    test    %rdx, %rdx
    js      .Linner_done            /* j < 0 -> exit inner loop */
    cmp     %rax, (%rsi, %rdx, 8)   /* compare a[j] with key */
    jle     .Linner_done            /* a[j] <= key -> exit inner loop */
    mov     (%rsi, %rdx, 8), %r8    /* a[j] > key: move a[j] to a[j+1] */
    mov     %r8, 8(%rsi, %rdx, 8)
    dec     %rdx                    /* j-- */
    jmp     .Linner_loop

.Linner_done:
    mov     %rax, 8(%rsi, %rdx, 8)  /* store key at a[j+1] */
    inc     %rcx
    cmp     $8, %rcx
    jne     .Louter_loop            /* next i */

    add     $64, %rsi               /* advance to next group (8*8 bytes) */
    dec     %rdi
    jnz     .Lgroup_loop

.Lreturn:
    ret

.size sort8, .-sort8

.section .text
.globl sort8
.type sort8, @function
sort8:
    /* System V AMD64 ABI: rdi = n, rsi = a */
    /* n is a positive multiple of 8. Convert to group count (n / 8). */
    shrq $3, %rdi                   /* rdi = number of groups */
    testq %rdi, %rdi
    jz .Lreturn                     /* no groups (should not happen per spec) */

.Lgroup_loop:
    /* Insertion sort the 8 elements at (%rsi) */
    movq $1, %rcx                   /* outer index i = 1 */

.Louter_loop:
    /* key = a[i] */
    movq (%rsi, %rcx, 8), %rax
    /* j = i - 1 */
    leaq -1(%rcx), %rdx

.Linner_loop:
    /* while j >= 0 */
    testq %rdx, %rdx
    js .Linsert_key                 /* j < 0, exit inner loop */

    /* Load a[j] into temporary register */
    movq (%rsi, %rdx, 8), %r8
    /* Signed comparison: a[j] > key ? */
    cmpq %rax, %r8
    jle .Linsert_key                /* a[j] <= key, exit inner loop */

    /* Shift a[j] right to a[j+1] */
    movq %r8, 8(%rsi, %rdx, 8)
    /* j-- */
    decq %rdx
    jmp .Linner_loop

.Linsert_key:
    /* Store key at a[j+1] */
    movq %rax, 8(%rsi, %rdx, 8)

    /* Next i */
    incq %rcx
    cmpq $8, %rcx
    jne .Louter_loop

    /* Advance to next group (8 elements * 8 bytes = 64 bytes) */
    addq $64, %rsi
    decq %rdi
    jnz .Lgroup_loop

.Lreturn:
    retq

.size sort8, .-sort8

.text
.globl sort8
.type sort8, @function
sort8:
    /* rdi = n (number of elements), rsi = a (pointer) */
    /* Convert n to number of groups: n / 8 */
    shr $3, %rdi          # rdi = n >> 3 (number of groups)
    test %rdi, %rdi
    jz .Ldone

.Lgroup_loop:
    /* Process one group of 8 elements at %rsi */
    /* Outer loop: i from 1 to 7 */
    mov $1, %rcx          # i = 1
.Louter_loop:
    /* Load key = a[i] */
    mov (%rsi, %rcx, 8), %rax   # key = a[i]
    /* j = i - 1 */
    lea -1(%rcx), %rdx    # j = i - 1

.Linner_loop:
    /* Check if j < 0 */
    test %rdx, %rdx
    js .Linsert           # if j < 0, exit inner loop
    /* Compare a[j] with key (signed) */
    cmp %rax, (%rsi, %rdx, 8)   # a[j] - key
    jle .Linsert          # if a[j] <= key, exit inner loop
    /* Shift a[j] to a[j+1] */
    mov (%rsi, %rdx, 8), %r8
    mov %r8, 8(%rsi, %rdx, 8)
    /* j-- */
    dec %rdx
    jmp .Linner_loop

.Linsert:
    /* Store key at a[j+1] */
    mov %rax, 8(%rsi, %rdx, 8)

    /* Next i */
    inc %rcx
    cmp $8, %rcx
    jne .Louter_loop

    /* Next group */
    add $64, %rsi         # advance pointer by 8*8 = 64 bytes
    dec %rdi
    jnz .Lgroup_loop

.Ldone:
    ret

.size sort8, .-sort8

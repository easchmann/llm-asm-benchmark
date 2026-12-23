/* sort8.S - sorts each contiguous group of 8 signed 64-bit integers in place */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements, multiple of 8) */
    /* rsi = a (pointer to array) */

    mov     rax, rdi            # rax = n
    shr     rax, 3              # rax = n/8 = number of groups
    test    rax, rax
    jz      .Lend               # no groups (should not happen per spec)

.Lgroup_loop:
    /* rsi points to the current group of 8 longs */
    /* insertion sort on the 8 elements at rsi */

    mov     rcx, 1              # outer index i = 1

.Louter_loop:
    mov     rax, [rsi + rcx*8]  # rax = key = a[i]
    mov     rdx, rcx
    dec     rdx                 # rdx = j = i-1

.Linner_loop:
    test    rdx, rdx            # check if j < 0
    js      .Linsert            # if negative, exit inner loop

    mov     r8, [rsi + rdx*8]   # r8 = a[j]
    cmp     r8, rax             # signed comparison: a[j] > key ?
    jle     .Linsert            # if a[j] <= key, exit inner loop

    /* shift a[j] to a[j+1] */
    mov     [rsi + rdx*8 + 8], r8
    dec     rdx                 # j--
    jmp     .Linner_loop

.Linsert:
    mov     [rsi + rdx*8 + 8], rax   # store key at a[j+1]

    inc     rcx                 # i++
    cmp     rcx, 8
    jne     .Louter_loop        # loop while i < 8

    /* advance to next group */
    add     rsi, 64             # 8 * 8 bytes
    dec     rax                 # decrement group count
    jnz     .Lgroup_loop

.Lend:
    ret

.size sort8, .-sort8

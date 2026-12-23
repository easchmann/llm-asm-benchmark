.text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements), rsi = a (pointer to array)
    # n is a positive multiple of 8
    shr $3, %rdi            # rdi = number of groups (n / 8)
    test %rdi, %rdi
    jz .Lreturn             # no groups (should not happen per constraints)

.Lgroup_loop:
    # rsi points to the current group of 8 longs
    mov $1, %rcx            # i = 1 (outer insertion sort index)

.Louter_loop:
    mov (%rsi, %rcx, 8), %rax   # key = a[i]
    mov %rcx, %rdx
    dec %rdx                # j = i - 1

.Linner_loop:
    test %rdx, %rdx
    js .Linsert             # if j < 0, exit inner loop
    mov (%rsi, %rdx, 8), %r8    # tmp = a[j]
    cmp %rax, %r8           # compare a[j] with key (signed)
    jle .Linsert            # if a[j] <= key, exit inner loop
    mov %r8, 8(%rsi, %rdx, 8)   # a[j+1] = a[j]
    dec %rdx
    jmp .Linner_loop

.Linsert:
    mov %rax, 8(%rsi, %rdx, 8)  # a[j+1] = key
    inc %rcx
    cmp $7, %rcx
    jle .Louter_loop        # continue for i = 1..7

    add $64, %rsi           # advance to next group (8 elements * 8 bytes)
    dec %rdi
    jnz .Lgroup_loop

.Lreturn:
    ret
.size sort8, .-sort8

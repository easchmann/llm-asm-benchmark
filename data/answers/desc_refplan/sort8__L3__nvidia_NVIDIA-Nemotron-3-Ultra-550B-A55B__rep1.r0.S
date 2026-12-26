.globl sort8
.type sort8, @function
sort8:
    shr $3, %rdi            # rdi = number of groups (n/8)
    test %rdi, %rdi
    jz .Lend                # if no groups, return

.Lgroup_loop:
    # insertion sort on 8 elements at %rsi
    mov $1, %rcx            # i = 1
.Louter_loop:
    mov (%rsi, %rcx, 8), %rax   # key = a[i]
    lea -1(%rcx), %rdx          # j = i - 1
.Linner_loop:
    test %rdx, %rdx
    js .Linsert                 # if j < 0, break
    cmp %rax, (%rsi, %rdx, 8)   # compare key with a[j] (signed)
    jle .Linsert                # if a[j] <= key, break
    mov (%rsi, %rdx, 8), %r8    # temp = a[j]
    mov %r8, 8(%rsi, %rdx, 8)   # a[j+1] = a[j]
    dec %rdx                    # j--
    jmp .Linner_loop
.Linsert:
    mov %rax, 8(%rsi, %rdx, 8)  # a[j+1] = key
    inc %rcx                    # i++
    cmp $8, %rcx
    jne .Louter_loop

    add $64, %rsi               # advance to next group (8*8 bytes)
    dec %rdi
    jnz .Lgroup_loop
.Lend:
    ret

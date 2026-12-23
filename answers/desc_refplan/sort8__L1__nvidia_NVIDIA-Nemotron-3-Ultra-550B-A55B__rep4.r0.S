.section .text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements), rsi = a (pointer to array)
    shr $3, %rdi          # rdi = number of groups (n / 8)
    test %rdi, %rdi
    jz .Lend

.Lgroup_loop:
    # Insertion sort on the 8 elements at (%rsi)
    mov $1, %ecx          # i = 1
.Louter_loop:
    mov (%rsi, %rcx, 8), %rax   # rax = key = a[i]
    lea -1(%rcx), %rdx          # rdx = j = i - 1
.Linner_loop:
    test %rdx, %rdx
    js .Linsert                 # if j < 0, break
    mov (%rsi, %rdx, 8), %r8    # r8 = a[j]
    cmp %rax, %r8               # compare a[j] with key (signed)
    jle .Linsert                # if a[j] <= key, break
    mov %r8, 8(%rsi, %rdx, 8)   # a[j+1] = a[j]
    dec %rdx
    jmp .Linner_loop
.Linsert:
    mov %rax, 8(%rsi, %rdx, 8)  # a[j+1] = key
    inc %rcx
    cmp $8, %rcx
    jne .Louter_loop

    add $64, %rsi           # advance to next group (8 * 8 bytes)
    dec %rdi
    jnz .Lgroup_loop

.Lend:
    ret
.size sort8, .-sort8

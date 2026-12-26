.section .text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements), rsi = a (pointer to array)
    # n is a positive multiple of 8

    # Convert element count to group count (each group = 8 elements)
    shr $3, %rdi              # rdi = n / 8
    test %rdi, %rdi
    jz  .Ldone                # no groups (should not happen per constraints)

.Lgroup_loop:
    # Insertion sort on the 8 elements at %rsi
    mov $1, %rcx              # outer index i = 1
.Louter_loop:
    # Load key = a[i]
    mov (%rsi, %rcx, 8), %rax
    # Inner index j = i - 1
    lea -1(%rcx), %rdx
.Linner_loop:
    # Check j >= 0
    test %rdx, %rdx
    js  .Linner_done          # if j < 0, exit inner loop
    # Signed comparison: a[j] > key ?
    cmp %rax, (%rsi, %rdx, 8)
    jle .Linner_done          # if a[j] <= key, exit inner loop
    # Shift a[j] to a[j+1]
    mov (%rsi, %rdx, 8), %r8
    mov %r8, 8(%rsi, %rdx, 8)
    dec %rdx                  # j--
    jmp .Linner_loop
.Linner_done:
    # Insert key at a[j+1]
    mov %rax, 8(%rsi, %rdx, 8)
    inc %rcx                  # i++
    cmp $8, %rcx
    jne .Louter_loop          # repeat for i = 1..7

    # Advance to next group (8 elements * 8 bytes = 64 bytes)
    add $64, %rsi
    dec %rdi
    jnz .Lgroup_loop

.Ldone:
    ret
.size sort8, .-sort8

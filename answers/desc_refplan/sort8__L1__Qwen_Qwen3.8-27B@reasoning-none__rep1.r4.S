    .file   "sort8.S"
    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4
sort8:
    # rdi = n, rsi = a
    # n is a positive multiple of 8
    shr     rdi, 3          # rdi = number of groups (n/8)

.Lgroups:
    test    rdi, rdi
    je      .Ldone

    # Sort 8 elements at [rsi] using insertion sort
    # a[i] is at rsi + i*8

    # i = 1
    mov     rcx, 1          # rcx = i (1 to 7)

.Li_loop:
    # key = a[i]
    lea     r9, [rsi + rcx*8]
    mov     r8, [r9]

    # j = i - 1
    mov     rdx, rcx
    dec     rdx             # rdx = j = i - 1

.Lj_loop:
    # while (j >= 0 && a[j] > key)
    test    rdx, rdx
    js      .Lplace_key     # if j < 0, break

    # Compare a[j] > key (signed)
    lea     r9, [rsi + rdx*8]
    cmp     [r9], r8
    jle     .Lplace_key     # if a[j] <= key, break

    # Shift a[j] to a[j+1]
    # Load a[j]
    mov     rax, [r9]
    # Store to a[j+1]: address = rsi + (rdx+1)*8
    lea     r9, [rsi + rdx*8 + 8]
    mov     [r9], rax

    dec     rdx
    jmp     .Lj_loop

.Lplace_key:
    # a[j+1] = key
    # Compute address of a[j+1]
    lea     r9, [rsi + rdx*8 + 8]
    mov     [r9], r8

    inc     rcx
    cmp     rcx, 8
    jl      .Li_loop

    # Advance to next group
    add     rsi, 64
    dec     rdi
    jmp     .Lgroups

.Ldone:
    ret
    .size   sort8, .-sort8

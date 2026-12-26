.text
.globl sort8
.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # compute number of groups: n / 8
    mov     r8, rsi            # r8 = pointer to current group start
    shr     rdi, 3             # rdi = n / 8 = number of groups

    # If no groups, return
    test    rdi, rdi
    jz      .Ldone

.Lgroup_loop:
    # Sort 8 elements starting at r8 using insertion sort
    # Elements are at r8 + 0*8, r8 + 1*8, ..., r8 + 7*8

    # i = 1 to 7
    # We'll use a counter: start with i=1, go up to 7

    mov     ecx, 1             # i = 1

.Li_loop:
    # key = a[i]
    mov     rax, [r8 + rcx*8]  # rax = key = a[i]
    mov     edx, ecx           # j = i
    sub     edx, 1             # j = i - 1

    # Now inner while loop: while j >= 0 and a[j] > key
    # We need j >= 0, so check edx >= 0

.Lj_loop:
    # Check if j >= 0
    cmp     edx, 0
    jl      .Lplace_key        # if j < 0, place key at j+1

    # Compare a[j] with key (signed)
    mov     r9, [r8 + rdx*8]   # r9 = a[j]
    cmp     r9, rax
    jle     .Lplace_key        # if a[j] <= key, stop (stable: don't move past equals)

    # a[j+1] = a[j]
    mov     rcx, rdx           # rcx = j
    add     rcx, 1             # rcx = j + 1
    mov     [r8 + rcx*8], r9   # a[j+1] = a[j]

    # j = j - 1
    sub     rdx, 1
    jmp     .Lj_loop

.Lplace_key:
    # Place key at position j+1
    # j is in rdx (which is i-1 or less)
    mov     rcx, rdx
    add     rcx, 1             # position = j + 1
    mov     [r8 + rcx*8], rax  # a[j+1] = key

    # Next i
    add     ecx, 1
    cmp     ecx, 8
    jl      .Li_loop

    # Next group
    add     r8, 64             # advance to next group (8 * 8 = 64 bytes)
    dec     rdi
    jnz     .Lgroup_loop

.Ldone:
    ret

.size sort8, .-sort8

# void sort8(long n, long *a)
# Sorts each aligned group of 8 longs in place with an insertion sort.
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a
    mov   r9, rdi
    shr   r9, 3              # r9 = number of groups (n/8), n is positive multiple of 8
    je    .Ldone             # n == 0 handled defensively (spec says n > 0)

.Lgroup:
    # Insertion sort of the 8 longs at [rsi .. rsi+56]
    mov   rcx, 1             # rcx = i = 1
.Li_loop:
    mov   rax, [rsi + rcx*8] # rax = key = a[i]
    lea   rdx, [rcx - 1]     # rdx = j = i - 1
.Lj_loop:
    test  rdx, rdx
    js    .Linsert           # j < 0 -> place key at a[0]
    mov   r8, [rsi + rdx*8]  # r8 = a[j]
    cmp   r8, rax
    jle   .Linsert           # a[j] <= key (signed) -> stop shifting
    mov   [rsi + rdx*8 + 8], r8   # a[j+1] = a[j]
    dec   rdx
    jmp   .Lj_loop
.Linsert:
    mov   [rsi + rdx*8 + 8], rax  # a[j+1] = key
    inc   rcx
    cmp   rcx, 8
    jl    .Li_loop           # i < 8 -> next key

    add   rsi, 64            # advance to next group
    dec   r9
    jne   .Lgroup

.Ldone:
    ret
    .size sort8, . - sort8

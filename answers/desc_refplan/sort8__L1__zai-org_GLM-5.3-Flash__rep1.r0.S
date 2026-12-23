# sort8: sort each group of 8 consecutive longs in ascending order.
# void sort8(long n, long *a)
# System V AMD64: n in rdi, a in rsi.

    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # r8 = number of groups = n / 8
    mov     r8, rdi
    shr     r8, 3
    test    r8, r8
    jz      .Ldone                  # nothing to do (defensive)

    # Per group: insertion sort of a[0..7]
    # rcx = i (index of key, 1..7)
    # rax = key
    # rdx = j (index scanning leftwards)
    # r9  = temporary for shifting
.Lgroup:
    mov     rcx, 1                  # i = 1
.Liloop:
    mov     rax, [rsi + rcx*8]      # key = a[i]
    lea     rdx, [rcx - 1]          # j = i - 1
.Ljloop:
    test    rdx, rdx
    js      .Lplace                 # j < 0 -> insert
    cmp     [rsi + rdx*8], rax      # signed compare a[j] > key ?
    jle     .Lplace                 # a[j] <= key -> insert here
    mov     r9, [rsi + rdx*8]       # a[j+1] = a[j]
    mov     [rsi + rdx*8 + 8], r9
    dec     rdx
    jmp     .Ljloop
.Lplace:
    mov     [rsi + rdx*8 + 8], rax  # a[j+1] = key
    inc     rcx
    cmp     rcx, 7
    jbe     .Liloop                 # while i <= 7

    add     rsi, 64                 # next group of 8 longs
    dec     r8
    jnz     .Lgroup
.Ldone:
    ret
    .size sort8, .-sort8

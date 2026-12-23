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
    mov     rcx, 1          # i = 1

.Li_loop:
    # r8 = key = a[i]
    mov     r8, QWORD PTR [rsi + rcx*8]

    # j = i - 1
    lea     rdx, [rcx - 1]  # rdx = j (signed)

.Lj_loop:
    # if j < 0: break out (signed check)
    js      .Lplace_key
    test    rdx, rdx
    jz      .Lplace_key     # j == 0, we'll do one comparison then j becomes -1

    # Hmm, this is getting complicated. Let me use a cleaner loop structure.
    # 
    # Actually, let me just use: while (j >= 0 && a[j] > key)
    # I'll check j >= 0 first.

    cmp     QWORD PTR [rsi + rdx*8], r8
    jle     .Lplace_key

    # shift a[j] to a[j+1]
    mov     QWORD PTR [rsi + (rdx+1)*8], QWORD PTR [rsi + rdx*8]

    dec     rdx
    js      .Lplace_key

    jmp     .Lj_loop

.Lplace_key:
    lea     rax, [rsi + (rdx+1)*8]
    mov     QWORD PTR [rax], r8

    inc     rcx
    cmp     rcx, 8
    jl      .Li_loop

    add     rsi, 64
    dec     rdi
    jmp     .Lgroups

.Ldone:
    ret
    .size   sort8, .-sort8

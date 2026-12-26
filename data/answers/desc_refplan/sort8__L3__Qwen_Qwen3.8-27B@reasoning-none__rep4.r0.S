    .globl sort8
    .type sort8, @function

sort8:
    # n in rdi, a in rsi
    # groups = n >> 3
    movq    rdx, rdi
    shrq    rdx, 3
    # rsi points to current group
    # loop over groups
.Lgroup_loop:
    testq   rdx, rdx
    je      .Ldone
    # rsi = pointer to current group of 8 elements
    # Insertion sort on 8 elements
    # i = 1 to 7
    movq    rcx, $1
.Louter:
    cmpq    rcx, $7
    jg      .Lnext_group
    # key = a[i]
    movq    rax, 0(rsi, rcx, 8)
    # j = i - 1
    movq    rdx, rcx
    decq    rdx
.Linner:
    # while j >= 0 and a[j] > key
    cmpq    rdx, $0
    jl      .Linsert
    # a[j] = r8
    movq    r8, 0(rsi, rdx, 8)
    cmpq    r8, rax
    jle     .Linsert
    # a[j+1] = a[j]
    lea     r9, 1(rdx)
    movq    0(rsi, r9, 8), r8
    decq    rdx
    jmp     .Linner
.Linsert:
    # a[j+1] = key
    lea     r9, 1(rdx)
    movq    0(rsi, r9, 8), rax
    incq    rcx
    jmp     .Louter
.Lnext_group:
    # advance to next group
    addq    rsi, $64
    decq    rdx
    jmp     .Lgroup_loop
.Ldone:
    ret

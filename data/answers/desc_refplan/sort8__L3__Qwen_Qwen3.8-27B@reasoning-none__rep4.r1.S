    .globl sort8
    .type sort8, @function

sort8:
    # n in rdi, a in rsi
    # groups = n >> 3
    movq    rdx, rdi
    shrq    $3, rdx
    # rsi points to current group
    # loop over groups
.Lgroup_loop:
    testq   rdx, rdx
    je      .Ldone
    # rsi = pointer to current group of 8 elements
    # Insertion sort on 8 elements
    # i = 1 to 7
    movq    $1, rcx
.Louter:
    cmpq    $7, rcx
    jg      .Lnext_group
    # key = a[i]
    movq    (rsi, rcx, 8), rax
    # j = i - 1
    movq    rcx, rdx
    decq    rdx
.Linner:
    # while j >= 0 and a[j] > key
    cmpq    $0, rdx
    jl      .Linsert
    # a[j] = r8
    movq    (rsi, rdx, 8), r8
    cmpq    rax, r8
    jle     .Linsert
    # a[j+1] = a[j]
    leaq    1(rdx), r9
    movq    r8, (rsi, r9, 8)
    decq    rdx
    jmp     .Linner
.Linsert:
    # a[j+1] = key
    leaq    1(rdx), r9
    movq    rax, (rsi, r9, 8)
    incq    rcx
    jmp     .Louter
.Lnext_group:
    # advance to next group
    addq    $64, rsi
    decq    rdx
    jmp     .Lgroup_loop
.Ldone:
    ret

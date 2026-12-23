    .globl sort8
    .type sort8, @function

    .macro cexch_asc a, b
        cmp \a, \b
        mov rbx, \a
        cmovg \a, \b
        cmovg \b, rbx
    .endm

    .macro cexch_desc a, b
        cmp \a, \b
        mov rbx, \a
        cmovl \a, \b
        cmovl \b, rbx
    .endm

sort8:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rcx, rdi
    shr rcx, 3
    jz .Ldone

.Lloop:
    mov r8,  [rsi]
    mov r9,  [rsi+8]
    mov r10, [rsi+16]
    mov r11, [rsi+24]
    mov r12, [rsi+32]
    mov r13, [rsi+40]
    mov r14, [rsi+48]
    mov r15, [rsi+56]

    # Bitonic sort for 8 elements (24 compare-exchanges)
    # Phase A: build bitonic sequence (first 4 ascending, last 4 descending)
    # Round 1: sort adjacent pairs
    cexch_asc  r8, r9
    cexch_desc r10, r11
    cexch_desc r12, r13
    cexch_asc  r14, r15

    # Round 2: merge within 4-element groups
    cexch_asc  r8, r10
    cexch_asc  r9, r11
    cexch_desc r12, r14
    cexch_desc r13, r15

    # Round 3: finalize 4-element sub-sorts
    cexch_asc  r8, r9
    cexch_asc  r10, r11
    cexch_desc r12, r13
    cexch_desc r14, r15

    # Phase B: merge the bitonic sequence into fully sorted
    # Round 4:
    cexch_asc r8, r12
    cexch_asc r9, r13
    cexch_asc r10, r14
    cexch_asc r11, r15

    # Round 5:
    cexch_asc r8, r10
    cexch_asc r9, r11
    cexch_asc r12, r14
    cexch_asc r13, r15

    # Round 6:
    cexch_asc r8, r9
    cexch_asc r10, r11
    cexch_asc r12, r13
    cexch_asc r14, r15

    mov [rsi],    r8
    mov [rsi+8],  r9
    mov [rsi+16], r10
    mov [rsi+24], r11
    mov [rsi+32], r12
    mov [rsi+40], r13
    mov [rsi+48], r14
    mov [rsi+56], r15

    add rsi, 64
    dec rcx
    jnz .Lloop
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

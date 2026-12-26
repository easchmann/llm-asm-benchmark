    .globl sort8
    .type sort8, @function

sort8:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rax, rdi
    shr     rax, 3              # rax = n/8 = number of groups
    test    rax, rax
    je      .Ldone

.Lloop:
    # Load 8 elements into registers
    mov     r8,  (%rsi)         # element 0
    mov     r9,  8(%rsi)        # element 1
    mov     r10, 16(%rsi)       # element 2
    mov     r11, 24(%rsi)       # element 3
    mov     r12, 32(%rsi)       # element 4
    mov     r13, 40(%rsi)       # element 5
    mov     r14, 48(%rsi)       # element 6
    mov     r15, 56(%rsi)       # element 7

    # Sorting network for 8 elements (21 compare-swaps)
    # Compare-swap: after CS(regA, regB): regA <= regB

    # Row 1: (0,1) (2,3) (4,5) (6,7)
    mov     rbx, r8
    cmp     r8, r9
    cmovg   r8, r9
    cmovge  r9, rbx

    mov     rbx, r10
    cmp     r10, r11
    cmovg   r10, r11
    cmovge  r11, rbx

    mov     rbx, r12
    cmp     r12, r13
    cmovg   r12, r13
    cmovge  r13, rbx

    mov     rbx, r14
    cmp     r14, r15
    cmovg   r14, r15
    cmovge  r15, rbx

    # Row 2: (0,2) (1,3) (4,6) (5,7)
    mov     rbx, r8
    cmp     r8, r10
    cmovg   r8, r10
    cmovge  r10, rbx

    mov     rbx, r9
    cmp     r9, r11
    cmovg   r9, r11
    cmovge  r11, rbx

    mov     rbx, r12
    cmp     r12, r14
    cmovg   r12, r14
    cmovge  r14, rbx

    mov     rbx, r13
    cmp     r13, r15
    cmovg   r13, r15
    cmovge  r15, rbx

    # Row 3: (0,4) (1,5) (2,6) (3,7)
    mov     rbx, r8
    cmp     r8, r12
    cmovg   r8, r12
    cmovge  r12, rbx

    mov     rbx, r9
    cmp     r9, r13
    cmovg   r9, r13
    cmovge  r13, rbx

    mov     rbx, r10
    cmp     r10, r14
    cmovg   r10, r14
    cmovge  r14, rbx

    mov     rbx, r11
    cmp     r11, r15
    cmovg   r11, r15
    cmovge  r15, rbx

    # Row 4: (2,4) (3,5)
    mov     rbx, r10
    cmp     r10, r12
    cmovg   r10, r12
    cmovge  r12, rbx

    mov     rbx, r11
    cmp     r11, r13
    cmovg   r11, r13
    cmovge  r13, rbx

    # Row 5: (1,4) (3,6)
    mov     rbx, r9
    cmp     r9, r12
    cmovg   r9, r12
    cmovge  r12, rbx

    mov     rbx, r11
    cmp     r11, r14
    cmovg   r11, r14
    cmovge  r14, rbx

    # Row 6: (2,4) (3,5)
    mov     rbx, r10
    cmp     r10, r12
    cmovg   r10, r12
    cmovge  r12, rbx

    mov     rbx, r11
    cmp     r11, r13
    cmovg   r11, r13
    cmovge  r13, rbx

    # Row 7: (1,2) (3,4) (5,6)
    mov     rbx, r9
    cmp     r9, r10
    cmovg   r9, r10
    cmovge  r10, rbx

    mov     rbx, r11
    cmp     r11, r12
    cmovg   r11, r12
    cmovge  r12, rbx

    mov     rbx, r13
    cmp     r13, r14
    cmovg   r13, r14
    cmovge  r14, rbx

    # Store 8 sorted elements back
    mov     (%rsi), r8
    mov     8(%rsi), r9
    mov     16(%rsi), r10
    mov     24(%rsi), r11
    mov     32(%rsi), r12
    mov     40(%rsi), r13
    mov     48(%rsi), r14
    mov     56(%rsi), r15

    add     rsi, 64
    dec     rax
    jne     .Lloop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

    .size sort8, .-sort8

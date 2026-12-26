    .globl sort8
    .type sort8, @function

sort8:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbp, rdi
    shr     rbp, 3
    test    rbp, rbp
    je      .Ldone

.Lloop:
    # Load 8 elements
    mov     rdi,   0(%rsi)
    mov     rbx,   8(%rsi)
    mov     rcx,  16(%rsi)
    mov     rdx,  24(%rsi)
    mov     r12,  32(%rsi)
    mov     r13,  40(%rsi)
    mov     r14,  48(%rsi)
    mov     r15,  56(%rsi)

    # Sorting network for 8 elements (19 comparators)
    # Mapping: 0=rdi 1=rbx 2=rcx 3=rdx 4=r12 5=r13 6=r14 7=r15

    # (0,1)
    mov     rax, rdi
    cmp     rdi, rbx
    cmovg   rdi, rbx
    cmovge  rbx, rax

    # (2,3)
    mov     rax, rcx
    cmp     rcx, rdx
    cmovg   rcx, rdx
    cmovge  rdx, rax

    # (4,5)
    mov     rax, r12
    cmp     r12, r13
    cmovg   r12, r13
    cmovge  r13, rax

    # (6,7)
    mov     rax, r14
    cmp     r14, r15
    cmovg   r14, r15
    cmovge  r15, rax

    # (0,2)
    mov     rax, rdi
    cmp     rdi, rcx
    cmovg   rdi, rcx
    cmovge  rcx, rax

    # (1,3)
    mov     rax, rbx
    cmp     rbx, rdx
    cmovg   rbx, rdx
    cmovge  rdx, rax

    # (4,6)
    mov     rax, r12
    cmp     r12, r14
    cmovg   r12, r14
    cmovge  r14, rax

    # (5,7)
    mov     rax, r13
    cmp     r13, r15
    cmovg   r13, r15
    cmovge  r15, rax

    # (0,4)
    mov     rax, rdi
    cmp     rdi, r12
    cmovg   rdi, r12
    cmovge  r12, rax

    # (1,5)
    mov     rax, rbx
    cmp     rbx, r13
    cmovg   rbx, r13
    cmovge  r13, rax

    # (2,6)
    mov     rax, rcx
    cmp     rcx, r14
    cmovg   rcx, r14
    cmovge  r14, rax

    # (3,7)
    mov     rax, rdx
    cmp     rdx, r15
    cmovg   rdx, r15
    cmovge  r15, rax

    # (2,4)
    mov     rax, rcx
    cmp     rcx, r12
    cmovg   rcx, r12
    cmovge  r12, rax

    # (3,5)
    mov     rax, rdx
    cmp     rdx, r13
    cmovg   rdx, r13
    cmovge  r13, rax

    # (1,4)
    mov     rax, rbx
    cmp     rbx, r12
    cmovg   rbx, r12
    cmovge  r12, rax

    # (3,6)
    mov     rax, rdx
    cmp     rdx, r14
    cmovg   rdx, r14
    cmovge  r14, rax

    # (1,2)
    mov     rax, rbx
    cmp     rbx, rcx
    cmovg   rbx, rcx
    cmovge  rcx, rax

    # (3,4)
    mov     rax, rdx
    cmp     rdx, r12
    cmovg   rdx, r12
    cmovge  r12, rax

    # (5,6)
    mov     rax, r13
    cmp     r13, r14
    cmovg   r13, r14
    cmovge  r14, rax

    # Store 8 sorted elements
    mov     0(%rsi),  rdi
    mov     8(%rsi),  rbx
    mov     16(%rsi), rcx
    mov     24(%rsi), rdx
    mov     32(%rsi), r12
    mov     40(%rsi), r13
    mov     48(%rsi), r14
    mov     56(%rsi), r15

    add     rsi, 64
    dec     rbp
    jne     .Lloop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size sort8, .-sort8

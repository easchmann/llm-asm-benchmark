.globl popcount
.text

popcount:
    # System V: rdi=n, rsi=a, rdx=counts
    # Callee-saved: rbx, rbp, r12-r15 (we use r12, r13, r14, r15)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rcx = i (index)
    xor     %rcx, %rcx

loop:
    cmp     %rdi, %rcx
    jge     .done

    # load a[i]
    mov     (%rsi,%rcx,8), %rax

    # Count bits in rax using a fast popcount:
    # We'll use a scalar approach with bit tricks (no hardware popcnt for portability)

    # Method: x - ((x >> 1) & 0x5555555555555555)
    mov     %rax, %r8
    shr     $1, %r8
    movabs  $0x5555555555555555, %r9
    and     %r9, %r8
    sub     %r8, %rax

    # then: (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    mov     %rax, %r8
    mov     %rax, %r9
    shr     $2, %r9
    movabs  $0x3333333333333333, %r10
    and     %r10, %r8
    and     %r10, %r9
    add     %r9, %r8
    mov     %r8, %rax

    # then: (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax
    movabs  $0x0F0F0F0F0F0F0F0F, %r9
    and     %r9, %rax

    # then: (x * 0x0101010101010101) >> 56
    movabs  $0x0101010101010101, %r8
    imul    %r8, %rax
    shr     $56, %rax

    # store to counts[i]
    mov     %rax, (%rdx,%rcx,8)

    inc     %rcx
    jmp     loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .text
    .globl sort8

    # Ascending compare-swap: if a > b, swap a and b.
    .macro CSWAP_ASC a, b
    mov     \a, %r13
    cmp     \b, \a
    cmovg   \b, \a
    cmovg   %r13, \b
    .endm

    # Descending compare-swap: if a < b, swap a and b.
    .macro CSWAP_DESC a, b
    mov     \a, %r13
    cmp     \b, \a
    cmovl   \b, \a
    cmovl   %r13, \b
    .endm

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rsi, %r12      # r12 = moving pointer into a

.Lloop:
    test    %rdi, %rdi
    jle     .Ldone

    # load the 8 elements of this group
    movq    0(%r12),  %rax
    movq    8(%r12),  %rbx
    movq    16(%r12), %rcx
    movq    24(%r12), %rdx
    movq    32(%r12), %r8
    movq    40(%r12), %r9
    movq    48(%r12), %r10
    movq    56(%r12), %r11

    # Bitonic sorting network for 8 elements (24 comparators)
    # positions: 0=rax 1=rbx 2=rcx 3=rdx 4=r8 5=r9 6=r10 7=r11

    # k=2, j=1
    CSWAP_ASC   %rax, %rbx   # (0,1)
    CSWAP_DESC  %rcx, %rdx   # (2,3)
    CSWAP_ASC   %r8,  %r9    # (4,5)
    CSWAP_DESC  %r10, %r11   # (6,7)

    # k=4, j=2
    CSWAP_ASC   %rax, %rcx   # (0,2)
    CSWAP_ASC   %rbx, %rdx   # (1,3)
    CSWAP_DESC  %r8,  %r10   # (4,6)
    CSWAP_DESC  %r9,  %r11   # (5,7)

    # k=4, j=1
    CSWAP_ASC   %rax, %rbx   # (0,1)
    CSWAP_ASC   %rcx, %rdx   # (2,3)
    CSWAP_DESC  %r8,  %r9    # (4,5)
    CSWAP_DESC  %r10, %r11   # (6,7)

    # k=8, j=4
    CSWAP_ASC   %rax, %r8    # (0,4)
    CSWAP_ASC   %rbx, %r9    # (1,5)
    CSWAP_ASC   %rcx, %r10   # (2,6)
    CSWAP_ASC   %rdx, %r11   # (3,7)

    # k=8, j=2
    CSWAP_ASC   %rax, %rcx   # (0,2)
    CSWAP_ASC   %rbx, %rdx   # (1,3)
    CSWAP_ASC   %r8,  %r10   # (4,6)
    CSWAP_ASC   %r9,  %r11   # (5,7)

    # k=8, j=1
    CSWAP_ASC   %rax, %rbx   # (0,1)
    CSWAP_ASC   %rcx, %rdx   # (2,3)
    CSWAP_ASC   %r8,  %r9    # (4,5)
    CSWAP_ASC   %r10, %r11   # (6,7)

    # store the sorted 8 elements back
    movq    %rax, 0(%r12)
    movq    %rbx, 8(%r12)
    movq    %rcx, 16(%r12)
    movq    %rdx, 24(%r12)
    movq    %r8,  32(%r12)
    movq    %r9,  40(%r12)
    movq    %r10, 48(%r12)
    movq    %r11, 56(%r12)

    add     $64, %r12
    sub     $8,  %rdi
    jmp     .Lloop

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

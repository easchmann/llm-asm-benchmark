    .text
    .globl  sort8
    .type   sort8, @function

# Compare-and-swap (signed): afterwards \x = min(\x,\y), \y = max(\x,\y).
# Uses %r12 as scratch.
.macro CMOV_SWAP x, y
    mov     \x, %r12
    cmp     \y, \x              # computes \x - \y
    cmovg   \y, \x              # if \x > \y: \x = \y   (min)
    cmovg   %r12, \y            # if \x > \y: \y = old \x (max)
.endm

# void sort8(long n /* rdi */, long *a /* rsi */)
sort8:
    push    %rbx
    push    %r12
    lea     (%rsi,%rdi,8), %rdi     # rdi = end pointer = a + n

.Lgroup:
    # Load 8 elements: index 0..7 in rax, rcx, rdx, r8, r9, r10, r11, rbx
    mov     0(%rsi),  %rax
    mov     8(%rsi),  %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %r8
    mov     32(%rsi), %r9
    mov     40(%rsi), %r10
    mov     48(%rsi), %r11
    mov     56(%rsi), %rbx

    # Optimal 8-input sorting network (19 comparators, depth 6)
    CMOV_SWAP %rax, %rcx            # (0,1)
    CMOV_SWAP %rdx, %r8             # (2,3)
    CMOV_SWAP %r9,  %r10            # (4,5)
    CMOV_SWAP %r11, %rbx            # (6,7)

    CMOV_SWAP %rax, %rdx            # (0,2)
    CMOV_SWAP %rcx, %r8             # (1,3)
    CMOV_SWAP %r9,  %r11            # (4,6)
    CMOV_SWAP %r10, %rbx            # (5,7)

    CMOV_SWAP %rcx, %rdx            # (1,2)
    CMOV_SWAP %r10, %r11            # (5,6)

    CMOV_SWAP %rax, %r9             # (0,4)
    CMOV_SWAP %rcx, %r10            # (1,5)
    CMOV_SWAP %rdx, %r11            # (2,6)
    CMOV_SWAP %r8,  %rbx            # (3,7)

    CMOV_SWAP %rdx, %r9             # (2,4)
    CMOV_SWAP %r8,  %r10            # (3,5)

    CMOV_SWAP %rcx, %rdx            # (1,2)
    CMOV_SWAP %r8,  %r9             # (3,4)
    CMOV_SWAP %r10, %r11            # (5,6)

    # Store back in ascending order
    mov     %rax, 0(%rsi)
    mov     %rcx, 8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %r8,  24(%rsi)
    mov     %r9,  32(%rsi)
    mov     %r10, 40(%rsi)
    mov     %r11, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi               # next group of 8 longs
    cmp     %rsi, %rdi
    jne     .Lgroup

    pop     %r12
    pop     %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits

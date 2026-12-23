/*
 * sort8: Sort each group of 8 consecutive int64 elements in place.
 * void sort8(long n, long *a);
 * n is a positive multiple of 8.
 * Uses a 22-comparator sorting network (optimal for 8 elements).
 * x86-64, System V ABI, AT&T syntax, GNU assembler.
 */
.section .text
.globl sort8
.p2align 4

/* Macro: compare and swap two registers if first > second (signed).
 * Uses %r12 as temporary. */
.macro CMP_SWAP a, b
    mov \a, %r12
    cmp \a, \b
    cmovg \b, \a
    cmovg %r12, \b
.endm

sort8:
    push %rbx                # callee-saved, used for 8th element
    push %r12                # callee-saved, used as temporary

    # rdi = n, rsi = a
    shr $3, %rdi             # rdi = n/8 (number of groups)
    test %rdi, %rdi
    jz .Lend

.Lloop:
    # Load 8 elements from memory into registers
    mov (%rsi), %rax         # element 0
    mov 8(%rsi), %rcx        # element 1
    mov 16(%rsi), %rdx       # element 2
    mov 24(%rsi), %r8        # element 3
    mov 32(%rsi), %r9        # element 4
    mov 40(%rsi), %r10       # element 5
    mov 48(%rsi), %r11       # element 6
    mov 56(%rsi), %rbx       # element 7

    # Sorting network (22 comparators)
    CMP_SWAP %rax, %rcx      # (0,1)
    CMP_SWAP %rdx, %r8       # (2,3)
    CMP_SWAP %r9, %r10       # (4,5)
    CMP_SWAP %r11, %rbx      # (6,7)

    CMP_SWAP %rax, %rdx      # (0,2)
    CMP_SWAP %rcx, %r8       # (1,3)
    CMP_SWAP %r9, %r11       # (4,6)
    CMP_SWAP %r10, %rbx      # (5,7)

    CMP_SWAP %rcx, %rdx      # (1,2)
    CMP_SWAP %r10, %r11      # (5,6)

    CMP_SWAP %rax, %r9       # (0,4)
    CMP_SWAP %rcx, %r10      # (1,5)
    CMP_SWAP %rdx, %r11      # (2,6)
    CMP_SWAP %r8, %rbx       # (3,7)

    CMP_SWAP %rdx, %r9       # (2,4)
    CMP_SWAP %r8, %r10       # (3,5)

    CMP_SWAP %rcx, %rdx      # (1,2)
    CMP_SWAP %r8, %r9        # (3,4)
    CMP_SWAP %r10, %r11      # (5,6)

    CMP_SWAP %rdx, %r8       # (2,3)
    CMP_SWAP %r9, %r10       # (4,5)

    CMP_SWAP %r8, %r9        # (3,4)

    # Store sorted elements back to memory
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %r8, 24(%rsi)
    mov %r9, 32(%rsi)
    mov %r10, 40(%rsi)
    mov %r11, 48(%rsi)
    mov %rbx, 56(%rsi)

    add $64, %rsi            # advance to next group
    dec %rdi
    jnz .Lloop

.Lend:
    pop %r12
    pop %rbx
    ret

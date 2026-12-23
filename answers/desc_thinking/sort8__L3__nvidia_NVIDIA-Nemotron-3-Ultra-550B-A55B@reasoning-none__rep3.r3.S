.section .text
.balign 16
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # RDI = n (positive multiple of 8)
    # RSI = a (pointer to array of longs)
    # RDI, RSI, RDX, RCX, R8, R9, R10, R11 are caller-saved.
    # RBX, RBP, R12-R15 are callee-saved.

    testq   %rdi, %rdi
    jz      .Ldone

    # Use callee-saved registers for loop state to survive the GPR sorting network
    movq    %rdi, %r12       # r12 = remaining elements (n)
    movq    %rsi, %r13       # r13 = current pointer (a)

.Lloop_groups:
    # Load 8 elements (64 bytes) into GPRs directly using MOV
    # This avoids AVX register pressure, VZEROUPPER issues, and complex shuffle logic.
    movq    (%r13), %rax       # a0
    movq    8(%r13), %rbx      # a1
    movq    16(%r13), %rcx     # a2
    movq    24(%r13), %rdx     # a3
    movq    32(%r13), %rsi     # a4
    movq    40(%r13), %rdi     # a5
    movq    48(%r13), %r8      # a6
    movq    56(%r13), %r9      # a7

    # Batcher's Odd-Even Mergesort Network for 8 elements (19 comparators)
    # Registers: 0:rax, 1:rbx, 2:rcx, 3:rdx, 4:rsi, 5:rdi, 6:r8, 7:r9
    # Macro: CMP_SWAP a, b  --> ensures a <= b (signed comparison)
    .macro CMP_SWAP a b
        cmpq \b, \a
        jle 99f
        xchgq \a, \b
    99:
    .endm

    # Stage 1: Sort 4 pairs (0,1), (2,3), (4,5), (6,7)
    CMP_SWAP %rax, %rbx
    CMP_SWAP %rcx, %rdx
    CMP_SWAP %rsi, %rdi
    CMP_SWAP %r8, %r9

    # Stage 2: Merge pairs into 4-sorted sequences (0,2), (1,3), (4,6), (5,7)
    CMP_SWAP %rax, %rcx
    CMP_SWAP %rbx, %rdx
    CMP_SWAP %rsi, %r8
    CMP_SWAP %rdi, %r9

    # Stage 3: Merge 4-sorted into 8-sorted (cross pairs) (1,2), (5,6)
    CMP_SWAP %rbx, %rcx
    CMP_SWAP %rdi, %r8

    # Stage 4: Merge outer pairs (0,4), (1,5), (2,6), (3,7)
    CMP_SWAP %rax, %rsi
    CMP_SWAP %rbx, %rdi
    CMP_SWAP %rcx, %r8
    CMP_SWAP %rdx, %r9

    # Stage 5: Inner cross (2,4), (3,5)
    CMP_SWAP %rcx, %rsi
    CMP_SWAP %rdx, %rdi

    # Stage 6: Adjacent cleanup (1,2), (3,4), (5,6)
    CMP_SWAP %rbx, %rcx
    CMP_SWAP %rdx, %rsi
    CMP_SWAP %rdi, %r8

    # Store sorted results back to memory
    movq    %rax, (%r13)
    movq    %rbx, 8(%r13)
    movq    %rcx, 16(%r13)
    movq    %rdx, 24(%r13)
    movq    %rsi, 32(%r13)
    movq    %rdi, 40(%r13)
    movq    %r8, 48(%r13)
    movq    %r9, 56(%r13)

    # Next group
    subq    $8, %r12
    addq    $64, %r13
    jnz     .Lloop_groups

.Ldone:
    ret

.size sort8, .-sort8

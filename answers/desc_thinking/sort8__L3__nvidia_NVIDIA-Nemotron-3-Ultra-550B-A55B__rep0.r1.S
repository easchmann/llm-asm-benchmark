.section .text
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers used for data
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: n in %rdi, a in %rsi
    movq %rdi, %rcx          # %rcx = n
    movq %rsi, %rdx          # %rdx = a
    shrq $3, %rcx            # %rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz .Ldone

.macro CMP_SWAP reg_a, reg_b, tmp
    # Sort ascending: reg_a <= reg_b
    # tmp is clobbered (use %rax)
    cmpq \reg_b, \reg_a
    movq \reg_a, \tmp
    cmovg \reg_b, \reg_a
    cmovg \tmp, \reg_b
.endm

.Lloop:
    # Load 8 elements (64 bytes) from memory into registers
    # r8=a0, r9=a1, r10=a2, r11=a3, r12=a4, r13=a5, r14=a6, r15=a7
    movq (%rdx), %r8
    movq 8(%rdx), %r9
    movq 16(%rdx), %r10
    movq 24(%rdx), %r11
    movq 32(%rdx), %r12
    movq 40(%rdx), %r13
    movq 48(%rdx), %r14
    movq 56(%rdx), %r15

    # --- Batcher's Bitonic Sorting Network for 8 elements (20 comparators) ---
    # Stage 1: (0,1) (2,3) (4,5) (6,7)
    CMP_SWAP %r8,  %r9,  %rax
    CMP_SWAP %r10, %r11, %rax
    CMP_SWAP %r12, %r13, %rax
    CMP_SWAP %r14, %r15, %rax

    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    CMP_SWAP %r8,  %r10, %rax
    CMP_SWAP %r9,  %r11, %rax
    CMP_SWAP %r12, %r14, %rax
    CMP_SWAP %r13, %r15, %rax

    # Stage 3: (1,2) (5,6)
    CMP_SWAP %r9,  %r10, %rax
    CMP_SWAP %r13, %r14, %rax

    # Stage 4: (0,4) (1,5) (2,6) (3,7)
    CMP_SWAP %r8,  %r12, %rax
    CMP_SWAP %r9,  %r13, %rax
    CMP_SWAP %r10, %r14, %rax
    CMP_SWAP %r11, %r15, %rax

    # Stage 5: (1,2) (3,4) (5,6)
    CMP_SWAP %r9,  %r10, %rax
    CMP_SWAP %r11, %r12, %rax
    CMP_SWAP %r13, %r14, %rax

    # Stage 6: (2,3) (4,5)
    CMP_SWAP %r10, %r11, %rax
    CMP_SWAP %r12, %r13, %rax

    # Stage 7: (3,4)
    CMP_SWAP %r11, %r12, %rax

    # Store sorted elements back to memory
    movq %r8,  (%rdx)
    movq %r9,  8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)
    movq %r12, 32(%rdx)
    movq %r13, 40(%rdx)
    movq %r14, 48(%rdx)
    movq %r15, 56(%rdx)

    # Advance to next group
    addq $64, %rdx
    decq %rcx
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size sort8, .-sort8

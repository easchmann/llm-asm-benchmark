.section .text
.global sort8
.type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements of 'a' into ascending order, in place.
# n is a positive multiple of 8.
# System V AMD64 ABI: n in RDI, a in RSI.
# Uses a scalar sorting network (branchless with CMOV) for each group of 8.
# Clobbers: RAX, RBX, RCX, RDX, R8, R9, R10, R11, R12, RDI, RSI, RFLAGS.
# Preserves: RBP, RBX, R12-R15 (we save/restore R12 and RBX because we use them).

sort8:
    # Save callee-saved registers we will use (RBX, R12)
    pushq   %rbx
    pushq   %r12

    # Compute number of groups: n / 8
    movq    %rdi, %rcx        # RCX = n
    shrq    $3, %rcx          # RCX = n / 8 (group count)
    testq   %rcx, %rcx
    jz      .Ldone            # if n==0, nothing to do

.Lgroup_loop:
    # Load 8 elements from memory (RSI) into registers:
    # RAX, RBX, RCX, RDX, R8, R9, R10, R11
    # But RCX is our loop counter, so we must load it last and then not overwrite it until next iteration.
    # We'll load into RAX, RBX, RDX, R8, R9, R10, R11, and use R12 for the 8th element temporarily,
    # then move loop counter to another register? Better: use RDI as loop counter (caller-saved, free to use).
    # Let's move group count to RDI.
    movq    %rcx, %rdi        # RDI = group count (we'll decrement RDI)
    # Now RCX is free for data.

    # Load 8 qwords (64 bytes) from [RSI]
    movq    (%rsi), %rax          # a[0]
    movq    8(%rsi), %rbx         # a[1]
    movq    16(%rsi), %rcx        # a[2]
    movq    24(%rsi), %rdx        # a[3]
    movq    32(%rsi), %r8         # a[4]
    movq    40(%rsi), %r9         # a[5]
    movq    48(%rsi), %r10        # a[6]
    movq    56(%rsi), %r11        # a[7]

    # ---- Sorting network for 8 elements (indices 0..7) ----
    # Registers mapping:
    # 0: RAX, 1: RBX, 2: RCX, 3: RDX, 4: R8, 5: R9, 6: R10, 7: R11
    # We use R12 as temporary for CMOV swaps.
    # Macro for compare-swap (if regA > regB then swap):
    #   cmp regA, regB
    #   mov regA, R12
    #   cmovg regB, regA
    #   cmovg R12, regB
    # But we can write it inline.

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    # (0,1): RAX, RBX
    cmpq    %rbx, %rax
    movq    %rax, %r12
    cmovg   %rbx, %rax
    cmovg   %r12, %rbx
    # (2,3): RCX, RDX
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    # (4,5): R8, R9
    cmpq    %r9, %r8
    movq    %r8, %r12
    cmovg   %r9, %r8
    cmovg   %r12, %r9
    # (6,7): R10, R11
    cmpq    %r11, %r10
    movq    %r10, %r12
    cmovg   %r11, %r10
    cmovg   %r12, %r11

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    # (0,2): RAX, RCX
    cmpq    %rcx, %rax
    movq    %rax, %r12
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx
    # (1,3): RBX, RDX
    cmpq    %rdx, %rbx
    movq    %rbx, %r12
    cmovg   %rdx, %rbx
    cmovg   %r12, %rdx
    # (4,6): R8, R10
    cmpq    %r10, %r8
    movq    %r8, %r12
    cmovg   %r10, %r8
    cmovg   %r12, %r10
    # (5,7): R9, R11
    cmpq    %r11, %r9
    movq    %r9, %r12
    cmovg   %r11, %r9
    cmovg   %r12, %r11

    # Step 3: (1,2), (5,6)
    # (1,2): RBX, RCX
    cmpq    %rcx, %rbx
    movq    %rbx, %r12
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx
    # (5,6): R9, R10
    cmpq    %r10, %r9
    movq    %r9, %r12
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    # (0,4): RAX, R8
    cmpq    %r8, %rax
    movq    %rax, %r12
    cmovg   %r8, %rax
    cmovg   %r12, %r8
    # (1,5): RBX, R9
    cmpq    %r9, %rbx
    movq    %rbx, %r12
    cmovg   %r9, %rbx
    cmovg   %r12, %r9
    # (2,6): RCX, R10
    cmpq    %r10, %rcx
    movq    %rcx, %r12
    cmovg   %r10, %rcx
    cmovg   %r12, %r10
    # (3,7): RDX, R11
    cmpq    %r11, %rdx
    movq    %rdx, %r12
    cmovg   %r11, %rdx
    cmovg   %r12, %r11

    # Step 5: (2,4), (3,5)
    # (2,4): RCX, R8
    cmpq    %r8, %rcx
    movq    %rcx, %r12
    cmovg   %r8, %rcx
    cmovg   %r12, %r8
    # (3,5): RDX, R9
    cmpq    %r9, %rdx
    movq    %rdx, %r12
    cmovg   %r9, %rdx
    cmovg   %r12, %r9

    # Step 6: (1,2), (3,4), (5,6)
    # (1,2): RBX, RCX
    cmpq    %rcx, %rbx
    movq    %rbx, %r12
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx
    # (3,4): RDX, R8
    cmpq    %r8, %rdx
    movq    %rdx, %r12
    cmovg   %r8, %rdx
    cmovg   %r12, %r8
    # (5,6): R9, R10
    cmpq    %r10, %r9
    movq    %r9, %r12
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    # Step 7: (2,3), (4,5)
    # (2,3): RCX, RDX
    cmpq    %rdx, %rcx
    movq    %rcx, %r12
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx
    # (4,5): R8, R9
    cmpq    %r9, %r8
    movq    %r8, %r12
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    # Step 8: (3,4)
    # (3,4): RDX, R8
    cmpq    %r8, %rdx
    movq    %rdx, %r12
    cmovg   %r8, %rdx
    cmovg   %r12, %r8

    # ---- End of sorting network ----
    # Registers now hold sorted values: RAX <= RBX <= RCX <= RDX <= R8 <= R9 <= R10 <= R11

    # Store back to memory
    movq    %rax, (%rsi)
    movq    %rbx, 8(%rsi)
    movq    %rcx, 16(%rsi)
    movq    %rdx, 24(%rsi)
    movq    %r8, 32(%rsi)
    movq    %r9, 40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    # Advance pointer to next group (64 bytes)
    addq    $64, %rsi

    # Decrement group counter and loop
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8

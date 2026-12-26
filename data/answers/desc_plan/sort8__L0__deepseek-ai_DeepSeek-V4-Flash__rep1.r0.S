    .text
    .globl sort8

sort8:
    # rdi = n
    # rsi = a

    # Compute number of blocks: n / 8
    movq %rdi, %rax
    shrq $3, %rax              # block_count

    # If block_count == 0, return
    testq %rax, %rax
    jz .Ldone

    # r9 = block index (0 .. block_count-1)
    xorl %r9d, %r9d

.Lblock_loop:
    # Compute base pointer for this block: a + r9*64
    leaq (%rsi, %r9, 8), %r8   # each element = 8 bytes, but we multiply index by 64 via lea trick:
                               # Actually 8 elements * 8 bytes = 64, so a + r9*64 = a + (r9*8)*8
                               # Use: r9*8 = r9*8; then *8 = r9*64, yes.
                               # Simpler: leaq (%rsi,%r9,8), then scale by 8? No: we want r9*64.
                               # We'll use leaq (%rsi,%r9,64) but that requires scale factor of 8? LEA supports scale 1,2,4,8.
                               # Better: compute base as a + r9*64 using shift.
    shlq $3, %r9               # r9 *= 8  (this changes r9, but we'll restore at end of loop)
    addq %r9, %r8               # r8 = a + r9*64   (not correct since r9 was multiplied by 8 but we need *64)

    # Oops above is wrong. Let's do it correctly:
    # We want r8 = a + block_index*64.
    # Save block_index elsewhere. Use r10 as block_index.
    # We'll rewrite the loop properly.

    # --- fixed loop setup ---
    # We'll use:
    #   r9  = block index (0..block_count-1)
    #   r10 = block count limit
    #   r8  = block base pointer
    #   rax, rcx, rdx = temporaries

    .p2align 4
.Lblock_loop_fixed:
    # r9 already holds block index (0-based)
    # r8 = a + r9*64
    movq %r9, %r11
    shlq $6, %r11              # r11 = r9*64
    leaq (%rsi, %r11), %r8     # r8 = a + r9*64

    # ===== Comparator 0: {0,1} =====
    movq 0(%r8), %rax
    movq 8(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp0end
    movq %rcx, 0(%r8)
    movq %rax, 8(%r8)
.Lcmp0end:

    # ===== Comparator 1: {2,3} =====
    movq 16(%r8), %rax
    movq 24(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp1end
    movq %rcx, 16(%r8)
    movq %rax, 24(%r8)
.Lcmp1end:

    # ===== Comparator 2: {4,5} =====
    movq 32(%r8), %rax
    movq 40(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp2end
    movq %rcx, 32(%r8)
    movq %rax, 40(%r8)
.Lcmp2end:

    # ===== Comparator 3: {6,7} =====
    movq 48(%r8), %rax
    movq 56(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp3end
    movq %rcx, 48(%r8)
    movq %rax, 56(%r8)
.Lcmp3end:

    # ===== Comparator 4: {0,2} =====
    movq 0(%r8), %rax
    movq 16(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp4end
    movq %rcx, 0(%r8)
    movq %rax, 16(%r8)
.Lcmp4end:

    # ===== Comparator 5: {1,3} =====
    movq 8(%r8), %rax
    movq 24(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp5end
    movq %rcx, 8(%r8)
    movq %rax, 24(%r8)
.Lcmp5end:

    # ===== Comparator 6: {4,6} =====
    movq 32(%r8), %rax
    movq 48(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp6end
    movq %rcx, 32(%r8)
    movq %rax, 48(%r8)
.Lcmp6end:

    # ===== Comparator 7: {5,7} =====
    movq 40(%r8), %rax
    movq 56(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp7end
    movq %rcx, 40(%r8)
    movq %rax, 56(%r8)
.Lcmp7end:

    # ===== Comparator 8: {1,2} =====
    movq 8(%r8), %rax
    movq 16(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp8end
    movq %rcx, 8(%r8)
    movq %rax, 16(%r8)
.Lcmp8end:

    # ===== Comparator 9: {5,6} =====
    movq 40(%r8), %rax
    movq 48(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp9end
    movq %rcx, 40(%r8)
    movq %rax, 48(%r8)
.Lcmp9end:

    # ===== Comparator 10: {0,4} =====
    movq 0(%r8), %rax
    movq 32(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp10end
    movq %rcx, 0(%r8)
    movq %rax, 32(%r8)
.Lcmp10end:

    # ===== Comparator 11: {3,7} =====
    movq 24(%r8), %rax
    movq 56(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp11end
    movq %rcx, 24(%r8)
    movq %rax, 56(%r8)
.Lcmp11end:

    # ===== Comparator 12: {1,5} =====
    movq 8(%r8), %rax
    movq 40(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp12end
    movq %rcx, 8(%r8)
    movq %rax, 40(%r8)
.Lcmp12end:

    # ===== Comparator 13: {2,6} =====
    movq 16(%r8), %rax
    movq 48(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp13end
    movq %rcx, 16(%r8)
    movq %rax, 48(%r8)
.Lcmp13end:

    # ===== Comparator 14: {1,4} =====
    movq 8(%r8), %rax
    movq 32(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp14end
    movq %rcx, 8(%r8)
    movq %rax, 32(%r8)
.Lcmp14end:

    # ===== Comparator 15: {3,6} =====
    movq 24(%r8), %rax
    movq 48(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp15end
    movq %rcx, 24(%r8)
    movq %rax, 48(%r8)
.Lcmp15end:

    # ===== Comparator 16: {2,4} =====
    movq 16(%r8), %rax
    movq 32(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp16end
    movq %rcx, 16(%r8)
    movq %rax, 32(%r8)
.Lcmp16end:

    # ===== Comparator 17: {3,5} =====
    movq 24(%r8), %rax
    movq 40(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp17end
    movq %rcx, 24(%r8)
    movq %rax, 40(%r8)
.Lcmp17end:

    # ===== Comparator 18: {3,4} =====
    movq 24(%r8), %rax
    movq 32(%r8), %rcx
    cmpq %rcx, %rax
    jle .Lcmp18end
    movq %rcx, 24(%r8)
    movq %rax, 32(%r8)
.Lcmp18end:

    # Advance to next block
    incq %r9
    cmpq %rax, %r9             # compare block_index with block_count (rax still holds block_count)
    jne .Lblock_loop_fixed

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits

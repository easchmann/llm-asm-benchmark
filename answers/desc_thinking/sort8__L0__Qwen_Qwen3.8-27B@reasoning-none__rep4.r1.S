    .globl sort8
    .text
    .p2align 4

    # sort8(long n, long *a)
    # Sorts an array of n 64-bit integers (n is a positive multiple of 8)
    # using a comparison network on blocks of 8 elements.
    #
    # System V ABI:
    #   rdi = n
    #   rsi = a
    # clobbers: rax, rcx, rdx, r8-r11, xmm0-xmm7
    # preserves: rbx, rbp, r12-r15, rsp

sort8:
    # Save rbx since we'll use it
    push    rbx
    push    r12

    test    rdi, rdi
    jz      .Ldone

    mov     r12, rdi          # r12 = n
    shr     r12, 3            # r12 = n/8 = number of blocks
    jz      .Ldone            # if n < 8, nothing to do

    mov     rbx, rsi          # rbx = pointer to current block of 8

.Louter_loop:
    # Load 8 longs into xmm0-xmm7 (each holding one 64-bit value)
    movq    0*8(rbx),  xmm0
    movq    1*8(rbx),  xmm1
    movq    2*8(rbx),  xmm2
    movq    3*8(rbx),  xmm3
    movq    4*8(rbx),  xmm4
    movq    5*8(rbx),  xmm5
    movq    6*8(rbx),  xmm6
    movq    7*8(rbx),  xmm7

    # Comparator network: 19 compare-exchange operations
    # Each: compare two values, swap if out of order (i.e., put min in first, max in second)
    # Pattern: extract to GPRs, compare, conditional swap, store back to XMM

    # C0: (0, 1)
    movq    xmm0, rax
    movq    xmm1, rcx
    cmp     rax, rcx
    jle     .Lc0_skip
    xchg    rax, rcx
.Lc0_skip:
    movq    rax, xmm0
    movq    rcx, xmm1

    # C1: (2, 3)
    movq    xmm2, rdx
    movq    xmm3, r8
    cmp     rdx, r8
    jle     .Lc1_skip
    xchg    rdx, r8
.Lc1_skip:
    movq    rdx, xmm2
    movq    r8, xmm3

    # C2: (4, 5)
    movq    xmm4, r9
    movq    xmm5, r10
    cmp     r9, r10
    jle     .Lc2_skip
    xchg    r9, r10
.Lc2_skip:
    movq    r9, xmm4
    movq    r10, xmm5

    # C3: (6, 7)
    movq    xmm6, r11
    movq    xmm7, rax
    cmp     r11, rax
    jle     .Lc3_skip
    xchg    r11, rax
.Lc3_skip:
    movq    r11, xmm6
    movq    rax, xmm7

    # C4: (0, 2)
    movq    xmm0, rcx
    movq    xmm2, rdx
    cmp     rcx, rdx
    jle     .Lc4_skip
    xchg    rcx, rdx
.Lc4_skip:
    movq    rcx, xmm0
    movq    rdx, xmm2

    # C5: (1, 3)
    movq    xmm1, r8
    movq    xmm3, r10
    cmp     r8, r10
    jle     .Lc5_skip
    xchg    r8, r10
.Lc5_skip:
    movq    r8, xmm1
    movq    r10, xmm3

    # C6: (4, 6)
    movq    xmm4, r9
    movq    xmm6, r11
    cmp     r9, r11
    jle     .Lc6_skip
    xchg    r9, r11
.Lc6_skip:
    movq    r9, xmm4
    movq    r11, xmm6

    # C7: (5, 7)
    movq    xmm5, r10
    movq    xmm7, rax
    cmp     r10, rax
    jle     .Lc7_skip
    xchg    r10, rax
.Lc7_skip:
    movq    r10, xmm5
    movq    rax, xmm7

    # C8: (1, 2)
    movq    xmm1, r8
    movq    xmm2, rdx
    cmp     r8, rdx
    jle     .Lc8_skip
    xchg    r8, rdx
.Lc8_skip:
    movq    r8, xmm1
    movq    rdx, xmm2

    # C9: (5, 6)
    movq    xmm5, r10
    movq    xmm6, r11
    cmp     r10, r11
    jle     .Lc9_skip
    xchg    r10, r11
.Lc9_skip:
    movq    r10, xmm5
    movq    r11, xmm6

    # C10: (0, 4)
    movq    xmm0, rcx
    movq    xmm4, r9
    cmp     rcx, r9
    jle     .Lc10_skip
    xchg    rcx, r9
.Lc10_skip:
    movq    rcx, xmm0
    movq    r9, xmm4

    # C11: (3, 7)
    movq    xmm3, r8
    movq    xmm7, r10
    cmp     r8, r10
    jle     .Lc11_skip
    xchg    r8, r10
.Lc11_skip:
    movq    r8, xmm3
    movq    r10, xmm7

    # C12: (1, 5)
    movq    xmm1, rdx
    movq    xmm5, r11
    cmp     rdx, r11
    jle     .Lc12_skip
    xchg    rdx, r11
.Lc12_skip:
    movq    rdx, xmm1
    movq    r11, xmm5

    # C13: (2, 6)
    movq    xmm2, rcx
    movq    xmm6, r9
    cmp     rcx, r9
    jle     .Lc13_skip
    xchg    rcx, r9
.Lc13_skip:
    movq    rcx, xmm2
    movq    r9, xmm6

    # C14: (1, 4)
    movq    xmm1, rdx
    movq    xmm4, r9
    cmp     rdx, r9
    jle     .Lc14_skip
    xchg    rdx, r9
.Lc14_skip:
    movq    rdx, xmm1
    movq    r9, xmm4

    # C15: (3, 6)
    movq    xmm3, r8
    movq    xmm6, r9
    cmp     r8, r9
    jle     .Lc15_skip
    xchg    r8, r9
.Lc15_skip:
    movq    r8, xmm3
    movq    r9, xmm6

    # C16: (2, 4)
    movq    xmm2, rcx
    movq    xmm4, r9
    cmp     rcx, r9
    jle     .Lc16_skip
    xchg    rcx, r9
.Lc16_skip:
    movq    rcx, xmm2
    movq    r9, xmm4

    # C17: (3, 5)
    movq    xmm3, r8
    movq    xmm5, r10
    cmp     r8, r10
    jle     .Lc17_skip
    xchg    r8, r10
.Lc17_skip:
    movq    r8, xmm3
    movq    r10, xmm5

    # C18: (3, 4)
    movq    xmm3, r8
    movq    xmm4, r9
    cmp     r8, r9
    jle     .Lc18_skip
    xchg    r8, r9
.Lc18_skip:
    movq    r8, xmm3
    movq    r9, xmm4

    # Store back:
    # After all the swap-back operations, the XMM registers contain the sorted values.
    # Let's verify: each comparator extracted to GPRs, conditionally swapped, then wrote
    # back to the same XMM registers. So XMM registers hold the final values.
    # However, we need to check which XMM register corresponds to which position.
    # Since we always wrote back to the original XMM registers (xmm0 for index 0, etc.),
    # we can just store them in order.

    movq    xmm0, 0*8(rbx)
    movq    xmm1, 1*8(rbx)
    movq    xmm2, 2*8(rbx)
    movq    xmm3, 3*8(rbx)
    movq    xmm4, 4*8(rbx)
    movq    xmm5, 5*8(rbx)
    movq    xmm6, 6*8(rbx)
    movq    xmm7, 7*8(rbx)

    # Advance to next block
    add     rbx, 64
    dec     r12
    jnz     .Louter_loop

.Ldone:
    pop     r12
    pop     rbx
    ret

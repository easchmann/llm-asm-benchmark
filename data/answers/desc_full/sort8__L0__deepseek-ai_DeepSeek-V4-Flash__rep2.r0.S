    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Process 8 elements per group

    xor     %r8, %r8                  # g = 0 (group offset)

.Lgroup_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    lea     (%rsi, %r8, 8), %r9       # v = a + g

    # Load 8 elements into ymm0
    vmovdqu (%r9), %ymm0
    vmovdqu %ymm0, %ymm1              # copy for later use

    # NET[0] = {0,1} compare and swap
    vpermq  $0x50, %ymm0, %ymm2      # ymm2 = [e0, e0, e1, e1]
    vpermq  $0xA5, %ymm1, %ymm3      # ymm3 = [e2, e3, e2, e3] (just a placeholder)

    # Actually simpler: do scalar for the 19 comparisons
    # Since we need conditional swaps, scalar is straightforward.
    # We'll just use the C code translated to assembly.

    # But for efficiency, we can do a sorting network with SIMD.
    # The 19 steps form a sorting network.

    # We'll use a hybrid: use ymm for 4-element swaps where possible.

    # Load the 8 elements into ymm0 for potential 4-wide operations.
    # The network can be split into:
    # First 4 compares: (0,1),(2,3),(4,5),(6,7) -> 4-wide compare/swap
    # Then (0,2),(1,3),(4,6),(5,7) -> also 4-wide
    # Then (1,2),(5,6) -> 2-wide
    # Then (0,4),(3,7),(1,5),(2,6) -> 4-wide
    # Then (1,4),(3,6),(2,4),(3,5),(3,4) -> remaining.

    # We can implement with ymm for the 4-wide steps.

    # Step 1: (0,1),(2,3),(4,5),(6,7)
    vpermq  $0xD8, %ymm0, %ymm1      # ymm1 = [e0, e1, e2, e3] (just original)
    # Extract odd/even for compare
    vpermq  $0x50, %ymm0, %ymm2      # ymm2 = [e0, e0, e1, e1] not correct
    # Alternative: use vpshufd for 32-bit but better: use vpermq with masks

    # Better: Free simpler: just use 64-bit scalar instructions for swaps.
    # The 19 compares will be done one by one on scalar registers.

    mov     (%r9), %rax               # e0
    mov     8(%r9), %rcx              # e1
    cmp     %rcx, %rax
    jle     .Lskip1
    mov     %rcx, (%r9)               # swap
    mov     %rax, 8(%r9)
.Lskip1:

    mov     16(%r9), %rax             # e2
    mov     24(%r9), %rcx             # e3
    cmp     %rcx, %rax
    jle     .Lskip2
    mov     %rcx, 16(%r9)
    mov     %rax, 24(%r9)
.Lskip2:

    mov     32(%r9), %rax             # e4
    mov     40(%r9), %rcx             # e5
    cmp     %rcx, %rax
    jle     .Lskip3
    mov     %rcx, 32(%r9)
    mov     %rax, 40(%r9)
.Lskip3:

    mov     48(%r9), %rax             # e6
    mov     56(%r9), %rcx             # e7
    cmp     %rcx, %rax
    jle     .Lskip4
    mov     %rcx, 48(%r9)
    mov     %rax, 56(%r9)
.Lskip4:

    # NET[4] = {0,2}
    mov     (%r9), %rax
    mov     16(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip5
    mov     %rcx, (%r9)
    mov     %rax, 16(%r9)
.Lskip5:

    # NET[5] = {1,3}
    mov     8(%r9), %rax
    mov     24(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip6
    mov     %rcx, 8(%r9)
    mov     %rax, 24(%r9)
.Lskip6:

    # NET[6] = {4,6}
    mov     32(%r9), %rax
    mov     48(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip7
    mov     %rcx, 32(%r9)
    mov     %rax, 48(%r9)
.Lskip7:

    # NET[7] = {5,7}
    mov     40(%r9), %rax
    mov     56(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip8
    mov     %rcx, 40(%r9)
    mov     %rax, 56(%r9)
.Lskip8:

    # NET[8] = {1,2}
    mov     8(%r9), %rax
    mov     16(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip9
    mov     %rcx, 8(%r9)
    mov     %rax, 16(%r9)
.Lskip9:

    # NET[9] = {5,6}
    mov     40(%r9), %rax
    mov     48(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip10
    mov     %rcx, 40(%r9)
    mov     %rax, 48(%r9)
.Lskip10:

    # NET[10] = {0,4}
    mov     (%r9), %rax
    mov     32(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip11
    mov     %rcx, (%r9)
    mov     %rax, 32(%r9)
.Lskip11:

    # NET[11] = {3,7}
    mov     24(%r9), %rax
    mov     56(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip12
    mov     %rcx, 24(%r9)
    mov     %rax, 56(%r9)
.Lskip12:

    # NET[12] = {1,5}
    mov     8(%r9), %rax
    mov     40(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip13
    mov     %rcx, 8(%r9)
    mov     %rax, 40(%r9)
.Lskip13:

    # NET[13] = {2,6}
    mov     16(%r9), %rax
    mov     48(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip14
    mov     %rcx, 16(%r9)
    mov     %rax, 48(%r9)
.Lskip14:

    # NET[14] = {1,4}
    mov     8(%r9), %rax
    mov     32(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip15
    mov     %rcx, 8(%r9)
    mov     %rax, 32(%r9)
.Lskip15:

    # NET[15] = {3,6}
    mov     24(%r9), %rax
    mov     48(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip16
    mov     %rcx, 24(%r9)
    mov     %rax, 48(%r9)
.Lskip16:

    # NET[16] = {2,4}
    mov     16(%r9), %rax
    mov     32(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip17
    mov     %rcx, 16(%r9)
    mov     %rax, 32(%r9)
.Lskip17:

    # NET[17] = {3,5}
    mov     24(%r9), %rax
    mov     40(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip18
    mov     %rcx, 24(%r9)
    mov     %rax, 40(%r9)
.Lskip18:

    # NET[18] = {3,4}
    mov     24(%r9), %rax
    mov     32(%r9), %rcx
    cmp     %rcx, %rax
    jle     .Lskip19
    mov     %rcx, 24(%r9)
    mov     %rax, 32(%r9)
.Lskip19:

    add     $8, %r8                   # g += 8
    jmp     .Lgroup_loop

.Ldone:
    ret
    .size sort8, .-sort8

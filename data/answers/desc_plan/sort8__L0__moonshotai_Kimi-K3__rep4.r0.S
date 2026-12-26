# sort8.s — in-place sort of n 64-bit signed longs, processed as independent
# groups of 8 elements using the fixed 19-comparator sorting network below.
#
#   NET = {0,1},{2,3},{4,5},{6,7},{0,2},{1,3},{4,6},{5,7},{1,2},{5,6},
#         {0,4},{3,7},{1,5},{2,6},{1,4},{3,6},{2,4},{3,5},{3,4}
#
# Each comparator is branchless: one cmp plus two cmovg (signed, matching
# C's '>' on long; no mispredictions, equal values stay put).
#
# Design notes (vector policy):
#   - Scalar GPR compare-exchange (4 cheap ops per comparator, no shuffles)
#     maps exactly onto the 8-value register network.
#   - AVX2 has no 64-bit signed min/max (vpminsq/vpmaxsq are AVX-512-only),
#     so a vector comparator would cost vpcmpgtq + 2x vpblendvb plus the
#     cross-lane permutes replacing register renames, plus 8xN transposes
#     to batch groups — strictly more work. OoO execution already overlaps
#     independent scalar groups across iterations.
#   - n is contracted to be a multiple of 8, so the group stride divides n
#     exactly and there is never a partial (tail) group. Remaining-elements
#     handling is therefore trivially exact under this scalar scheme.
#   - Bonus: no vzeroupper obligation, no alignment constraint on 'a'
#     (movq works with the 8-byte alignment long already requires).
#
# void sort8(long n /* rdi */, long *a /* rsi */)
# System V ABI. Leaf function: calls nothing. Callee-saved used: rbx, rbp
# (pushed/popped). r12-r15 untouched.
#
# Register map (steady state):
#   v[0..7] = r8, r9, r10, r11, rax, rcx, rdx, rbx
#   rbp     = scratch for every compare-exchange
#   rsi     = current group pointer (advances 64 bytes per group)
#   rdi     = end pointer a + 8n (byte address)

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# CE lo, hi: if lo > hi swap the two registers (signed 64-bit).
#   rbp <- lo        (mov does not touch flags)
#   cmp hi, lo       flags <- lo - hi
#   cmovg hi, lo     lo <- old hi = min(lo,hi)
#   cmovg rbp, hi    hi <- old lo = max(lo,hi)   (same flags, cmov keeps flags)
.macro CE lo, hi
        movq    \lo, %rbp
        cmpq    \hi, \lo
        cmovg   \hi, \lo
        cmovg   %rbp, \hi
.endm

sort8:
        pushq   %rbx
        pushq   %rbp

        cmpq    $8, %rdi                # defensive: n < 8 -> no-op
        jl      .Ldone                  # (contract: n is a positive multiple of 8)

        leaq    (%rsi,%rdi,8), %rdi     # rdi = a + 8*n bytes = end pointer; n dead

        .p2align 4
.Lloop:
        # ---- load group v[0..7] ----
        movq    0(%rsi),  %r8           # v0
        movq    8(%rsi),  %r9           # v1
        movq    16(%rsi), %r10          # v2
        movq    24(%rsi), %r11          # v3
        movq    32(%rsi), %rax          # v4
        movq    40(%rsi), %rcx          # v5
        movq    48(%rsi), %rdx          # v6
        movq    56(%rsi), %rbx          # v7

        # ---- 19-comparator sorting network (exact NET order) ----
        CE      %r8,  %r9               # (0,1)
        CE      %r10, %r11              # (2,3)
        CE      %rax, %rcx              # (4,5)
        CE      %rdx, %rbx              # (6,7)
        CE      %r8,  %r10              # (0,2)
        CE      %r9,  %r11              # (1,3)
        CE      %rax, %rdx              # (4,6)
        CE      %rcx, %rbx              # (5,7)
        CE      %r9,  %r10              # (1,2)
        CE      %rcx, %rdx              # (5,6)
        CE      %r8,  %rax              # (0,4)
        CE      %r11, %rbx              # (3,7)
        CE      %r9,  %rcx              # (1,5)
        CE      %r10, %rdx              # (2,6)
        CE      %r9,  %rax              # (1,4)
        CE      %r11, %rdx              # (3,6)
        CE      %r10, %rax              # (2,4)
        CE      %r11, %rcx              # (3,5)
        CE      %r11, %rax              # (3,4)

        # ---- store group back in place ----
        movq    %r8,  0(%rsi)
        movq    %r9,  8(%rsi)
        movq    %r10, 16(%rsi)
        movq    %r11, 24(%rsi)
        movq    %rax, 32(%rsi)
        movq    %rcx, 40(%rsi)
        movq    %rdx, 48(%rsi)
        movq    %rbx, 56(%rsi)

        addq    $64, %rsi               # next group (8 longs = 64 bytes)
        cmpq    %rdi, %rsi
        jb      .Lloop                  # exact hit since 8 | n

.Ldone:
        popq    %rbp
        popq    %rbx
        ret
        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits

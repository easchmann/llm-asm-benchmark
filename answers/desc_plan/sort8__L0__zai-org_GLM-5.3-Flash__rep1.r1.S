# void sort8(long n, long *a)
# Sorts each contiguous group of 8 elements of a[0..n-1] using the
# fixed 19-comparator sorting network, in place.
# a arrives in %rdi, n arrives in %rsi (System V AMD64).
#
# Register map:
#   %rdi : current group base pointer (a + 64*group), advances by 64 bytes
#   %rcx : group counter (n >> 3), exact since n is a positive multiple of 8
#   %rdx : single swap temporary for all comparators
#   element registers:
#     e0 -> %rsi   e1 -> %r8    e2 -> %r9    e3 -> %r10
#     e4 -> %r11   e5 -> %r12   e6 -> %r13   e7 -> %rax
#
# %r12 and %r13 are callee-saved in the System V ABI, so they are
# pushed on entry and popped before returning. Every other register
# used (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11) is caller-saved.
#
# Each comparator is the branchless 4-instruction pattern:
#     movq %Ri, %rdx      # temp = old Ri
#     cmpq %Rj, %Ri       # flags = Ri - Rj (signed, full 64-bit range)
#     cmovg  %Rj, %Ri     # Ri = Rj if Ri > Rj  -> minimum
#     cmovg  %rdx, %Rj    # Rj = old Ri         -> maximum
# The 19 comparators are emitted in exact network order with the
# register names hard-coded, so the NET table is never accessed.

    .text
    .globl sort8
sort8:
    pushq   %r12
    pushq   %r13

    # counter = n / 8 (exact; n is a positive multiple of 8)
    movq    %rsi, %rcx
    shrq    $3, %rcx

.Lloop:
    # ---- load the 8 elements of the current group ----
    movq    0(%rdi),  %rsi        # e0
    movq    8(%rdi),  %r8         # e1
    movq    16(%rdi), %r9         # e2
    movq    24(%rdi), %r10        # e3
    movq    32(%rdi), %r11        # e4
    movq    40(%rdi), %r12        # e5
    movq    48(%rdi), %r13        # e6
    movq    56(%rdi), %rax        # e7

    # ---- comparator  0: (0,1) ----
    movq    %rsi, %rdx
    cmpq    %r8, %rsi
    cmovg   %r8, %rsi
    cmovg   %rdx, %r8

    # ---- comparator  1: (2,3) ----
    movq    %r9, %rdx
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rdx, %r10

    # ---- comparator  2: (4,5) ----
    movq    %r11, %rdx
    cmpq    %r12, %r11
    cmovg   %r12, %r11
    cmovg   %rdx, %r12

    # ---- comparator  3: (6,7) ----
    movq    %r13, %rdx
    cmpq    %rax, %r13
    cmovg   %rax, %r13
    cmovg   %rdx, %rax

    # ---- comparator  4: (0,2) ----
    movq    %rsi, %rdx
    cmpq    %r9, %rsi
    cmovg   %r9, %rsi
    cmovg   %rdx, %r9

    # ---- comparator  5: (1,3) ----
    movq    %r8, %rdx
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rdx, %r10

    # ---- comparator  6: (4,6) ----
    movq    %r11, %rdx
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %rdx, %r13

    # ---- comparator  7: (5,7) ----
    movq    %r12, %rdx
    cmpq    %rax, %r12
    cmovg   %rax, %r12
    cmovg   %rdx, %rax

    # ---- comparator  8: (1,2) ----
    movq    %r8, %rdx
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rdx, %r9

    # ---- comparator  9: (5,6) ----
    movq    %r12, %rdx
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %rdx, %r13

    # ---- comparator 10: (0,4) ----
    movq    %rsi, %rdx
    cmpq    %r11, %rsi
    cmovg   %r11, %rsi
    cmovg   %rdx, %r11

    # ---- comparator 11: (3,7) ----
    movq    %r10, %rdx
    cmpq    %rax, %r10
    cmovg   %rax, %r10
    cmovg   %rdx, %rax

    # ---- comparator 12: (1,5) ----
    movq    %r8, %rdx
    cmpq    %r12, %r8
    cmovg   %r12, %r8
    cmovg   %rdx, %r12

    # ---- comparator 13: (2,6) ----
    movq    %r9, %rdx
    cmpq    %r13, %r9
    cmovg   %r13, %r9
    cmovg   %rdx, %r13

    # ---- comparator 14: (1,4) ----
    movq    %r8, %rdx
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rdx, %r11

    # ---- comparator 15: (3,6) ----
    movq    %r10, %rdx
    cmpq    %r13, %r10
    cmovg   %r13, %r10
    cmovg   %rdx, %r13

    # ---- comparator 16: (2,4) ----
    movq    %r9, %rdx
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rdx, %r11

    # ---- comparator 17: (3,5) ----
    movq    %r10, %rdx
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %rdx, %r12

    # ---- comparator 18: (3,4) ----
    movq    %r10, %rdx
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    # ---- store the sorted group back ----
    movq    %rsi, 0(%rdi)
    movq    %r8,  8(%rdi)
    movq    %r9,  16(%rdi)
    movq    %r10, 24(%rdi)
    movq    %r11, 32(%rdi)
    movq    %r12, 40(%rdi)
    movq    %r13, 48(%rdi)
    movq    %rax, 56(%rdi)

    # ---- advance to next group and loop ----
    addq    $64, %rdi
    decq    %rcx
    jnz     .Lloop

    popq    %r13
    popq    %r12
    ret

    .size   sort8, .-sort8

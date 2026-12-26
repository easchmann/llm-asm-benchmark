# ----------------------------------------------------------------------------
# sort8.S
#
# void sort8(long n, long *a)
#
#   rdi = n   (number of elements, a positive multiple of 8)
#   rsi = a   (pointer to n int64_t elements, sorted in place)
#
# Sorts each consecutive group of 8 longs into ascending order, in place.
#
# Implementation: for each 8-element block, load the elements into registers
# and run a fixed 19-comparator sorting network (optimal for 8 inputs) using
# branchless compare-exchange (cmp + cmovg), then store the block back.
#
# System V AMD64 ABI, GNU as, AT&T syntax.
# ----------------------------------------------------------------------------

    .text
    .globl  sort8
    .type   sort8, @function

# Compare-exchange macro (signed int64): afterwards \r1 = min, \r2 = max.
# Uses r13 as scratch.  mov does not clobber flags set by cmp.
.macro CE r1, r2
    cmp     \r2, \r1        # flags from (r1 - r2)
    mov     \r1, %r13       # save original r1
    cmovg   \r2, \r1        # if old r1 > r2: r1 = r2      -> min
    cmovg   %r13, \r2       # if old r1 > r2: r2 = old r1  -> max
.endm

sort8:
    push    %rbx
    push    %r12
    push    %r13

    lea     (%rsi,%rdi,8), %rbx     # rbx = one-past-the-end pointer (a + n)

.Lblock:
    # Load the 8 elements: e0..e7 = rax, rcx, rdx, r8, r9, r10, r11, r12
    mov      0(%rsi), %rax          # e0
    mov      8(%rsi), %rcx          # e1
    mov     16(%rsi), %rdx          # e2
    mov     24(%rsi), %r8           # e3
    mov     32(%rsi), %r9           # e4
    mov     40(%rsi), %r10          # e5
    mov     48(%rsi), %r11          # e6
    mov     56(%rsi), %r12          # e7

    # --- 8-input sorting network: 19 comparators, depth 6 ---
    # layer 1: (0,2) (1,3) (4,6) (5,7)
    CE      %rax, %rdx
    CE      %rcx, %r8
    CE      %r9,  %r11
    CE      %r10, %r12
    # layer 2: (0,4) (1,5) (2,6) (3,7)
    CE      %rax, %r9
    CE      %rcx, %r10
    CE      %rdx, %r11
    CE      %r8,  %r12
    # layer 3: (0,1) (2,3) (4,5) (6,7)
    CE      %rax, %rcx
    CE      %rdx, %r8
    CE      %r9,  %r10
    CE      %r11, %r12
    # layer 4: (2,4) (3,5)
    CE      %rdx, %r9
    CE      %r8,  %r10
    # layer 5: (1,4) (3,6)
    CE      %rcx, %r9
    CE      %r8,  %r11
    # layer 6: (1,2) (3,4) (5,6)
    CE      %rcx, %rdx
    CE      %r8,  %r9
    CE      %r10, %r11
    # --- network done: registers now hold e0 <= e1 <= ... <= e7 ---

    mov     %rax,   0(%rsi)
    mov     %rcx,   8(%rsi)
    mov     %rdx,  16(%rsi)
    mov     %r8,   24(%rsi)
    mov     %r9,   32(%rsi)
    mov     %r10,  40(%rsi)
    mov     %r11,  48(%rsi)
    mov     %r12,  56(%rsi)

    add     $64, %rsi               # advance to the next group of 8 longs
    cmp     %rbx, %rsi
    jb      .Lblock

    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits

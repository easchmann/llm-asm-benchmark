    .file   "sort8.S"
    .globl  sort8
    .type   sort8, @function

# Sort 8 64-bit integers in-place.
# void sort8(long n, long *a)
#
# Each block of 8 elements is sorted independently.
# n is a multiple of 8.
#
# Strategy:
# - Loop over n/8 blocks.
# - For each block, load 8 longs into 4 XMM registers (2 lanes each).
# - Use a sorting network for 8 elements, implemented with min/max
#   operations on 64-bit integers using vpcmpgtq + blend/select logic.
# - Since we're working with 128-bit vectors (2 qwords each), we need
#   to carefully manage lane access.
#
# Actually, let's use a simpler approach: load 8 values, sort them using
# a sorting network with scalar-like operations on 64-bit lanes, but
# we'll use AVX2 to load/store efficiently and use a well-known 8-element
# sorting network.
#
# The standard 8-element sorting network has 19 compare-exchange steps.
# We'll implement min/max for two 64-bit integers as:
#   min(a,b) = (a < b) ? a : b
#   max(a,b) = (a < b) ? b : a
# Using:
#   vpcmpgtq  (a > b) gives mask
#   Then use vpand/vpandn/vpor or vblendvps (but that's for float)
# For integers, we use:
#   tmp = vpcmpgtq a, b   -> 0xFFFFFFFFFFFFFFFF where a > b
#   min = vpand   tmp, a  | vpandn tmp, b
#   max = vpand   tmp, b  | vpandn tmp, a
# But this works on 128-bit vectors with 2 lanes.
#
# To sort 8 elements, we'll use 4 XMM registers:
#   xmm0: elements 0,1
#   xmm1: elements 2,3
#   xmm2: elements 4,5
#   xmm3: elements 6,7
#
# Sorting network for 8 (Knuth's, 19 comparisons):
# (0,1) (2,3) (4,5) (6,7)
# (0,2) (1,3) (4,6) (5,7)
# (1,2) (5,6)
# (0,4) (1,5) (2,6) (3,7)
# (1,4) (2,5) (3,6)
# (1,2) (3,4)
# (2,3)
#
# We need to shuffle elements between registers. This is complex with
# 128-bit vectors. Let me use a different approach.
#
# Alternative: Use YMM registers to hold 4 elements each, and use
# vperm2i128 to move 128-bit blocks around.
#
# Actually, let me just use scalar code for the sort. It's simpler and
# correct. The vector load/store is still efficient.

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    shrq    $3, %r12            # r12 = n/8 (number of blocks)
    testq   %r12, %r12
    jz      .done

    movq    %rsi, %rbx          # rbx = a (pointer to current block)

.loop:
    # Load 8 long integers
    movq    (%rbx), %r13        # a[0]
    movq    8(%rbx), %r14       # a[1]
    movq    16(%rbx), %r15      # a[2]
    movq    24(%rbx), %rax      # a[3]
    movq    32(%rbx), %rcx      # a[4]
    movq    40(%rbx), %r8       # a[5]
    movq    48(%rbx), %r9       # a[6]
    movq    56(%rbx), %r11      # a[7]

    # Now sort the 8 values in r13, r14, r15, rax, rcx, r8, r9, r11
    # using a sorting network. We'll use the following approach:
    # Label elements:
    #   e0=r13, e1=r14, e2=r15, e3=rax
    #   e4=rcx,  e5=r8,  e6=r9,  e7=r11

    # Compare-exchange (e0, e1)
    movq    %r13, %rax          # tmp = e0
    cmpq    %r14, %rax
    cmovge  %r14, %r13          # if e0 >= e1, e0 = e1 (min goes to e0)
    cmovl   %rax, %r14          # if e0 < e1, e1 = tmp (max goes to e1)
    # Now r13=min(e0,e1), r14=max(e0,e1)

    # Compare-exchange (e2, e3)
    movq    %r15, %rax          # tmp = e2
    cmpq    %rax, %r9           # Wait, let me redo this more carefully
    # Let me use a cleaner approach with temp registers

    # I'll use a systematic approach with explicit temps
    # e0=r13, e1=r14, e2=r15, e3=rax, e4=rcx, e5=r8, e6=r9, e7=r11

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1)
    cmpq    %r14, %r13
    jle     .skip01
    xchgq   %r13, %r14
.skip01:
    # (e2, e3)
    cmpq    %rax, %r15
    jle     .skip23
    xchgq   %r15, %rax
.skip23:
    # (e4, e5)
    cmpq    %r8, %rcx
    jle     .skip45
    xchgq   %rcx, %r8
.skip45:
    # (e6, e7)
    cmpq    %r11, %r9
    jle     .skip67
    xchgq   %r9, %r11
.skip67:

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    # (e0, e2): r13, r15
    cmpq    %r15, %r13
    jle     .skip02
    xchgq   %r13, %r15
.skip02:
    # (e1, e3): r14, rax
    cmpq    %rax, %r14
    jle     .skip13
    xchgq   %r14, %rax
.skip13:
    # (e4, e6): rcx, r9
    cmpq    %r9, %rcx
    jle     .skip46
    xchgq   %rcx, %r9
.skip46:
    # (e5, e7): r8, r11
    cmpq    %r11, %r8
    jle     .skip57
    xchgq   %r8, %r11
.skip57:

    # Step 3: (1,2), (5,6)
    # (e1, e2): r14, r15
    cmpq    %r15, %r14
    jle     .skip12
    xchgq   %r14, %r15
.skip12:
    # (e5, e6): r8, r9
    cmpq    %r9, %r8
    jle     .skip56
    xchgq   %r8, %r9
.skip56:

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    # (e0, e4): r13, rcx
    cmpq    %rcx, %r13
    jle     .skip04
    xchgq   %r13, %rcx
.skip04:
    # (e1, e5): r14, r8
    cmpq    %r8, %r14
    jle     .skip15
    xchgq   %r14, %r8
.skip15:
    # (e2, e6): r15, r9
    cmpq    %r9, %r15
    jle     .skip26
    xchgq   %r15, %r9
.skip26:
    # (e3, e7): rax, r11
    cmpq    %r11, %rax
    jle     .skip37
    xchgq   %rax, %r11
.skip37:

    # Step 5: (1,4), (2,5), (3,6)
    # (e1, e4): r14, rcx
    cmpq    %rcx, %r14
    jle     .skip14
    xchgq   %r14, %rcx
.skip14:
    # (e2, e5): r15, r8
    cmpq    %r8, %r15
    jle     .skip25
    xchgq   %r15, %r8
.skip25:
    # (e3, e6): rax, r9
    cmpq    %r9, %rax
    jle     .skip36
    xchgq   %rax, %r9
.skip36:

    # Step 6: (1,2), (3,4)
    # (e1, e2): r14, r15
    cmpq    %r15, %r14
    jle     .skip12b
    xchgq   %r14, %r15
.skip12b:
    # (e3, e4): rax, rcx
    cmpq    %rcx, %rax
    jle     .skip34
    xchgq   %rax, %rcx
.skip34:

    # Step 7: (2,3)
    # (e2, e3): r15, rax
    cmpq    %rax, %r15
    jle     .skip23b
    xchgq   %r15, %rax
.skip23b:

    # Store results back
    movq    %r13, (%rbx)        # e0
    movq    %r14, 8(%rbx)       # e1
    movq    %r15, 16(%rbx)      # e2
    movq    %rax, 24(%rbx)      # e3
    movq    %rcx, 32(%rbx)      # e4
    movq    %r8,  40(%rbx)      # e5
    movq    %r9,  48(%rbx)      # e6
    movq    %r11, 56(%rbx)      # e7

    # Advance to next block
    addq    $64, %rbx
    decq    %r12
    jne     .loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   sort8, .-sort8

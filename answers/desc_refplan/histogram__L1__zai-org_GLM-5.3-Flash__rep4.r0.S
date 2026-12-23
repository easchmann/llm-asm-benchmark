# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Implementation plan:
#   Registers:
#     rax : loop index (first over bins for clearing, then over data)
#     r8  : current data value (data[i])
#     Only caller-saved registers are used; nothing is saved.
#   Loops:
#     1. Clear hist: for b = 0 .. nbins-1, store 0 at hist + 8*b
#        (hist's initial contents are undefined, so it must be zeroed).
#     2. Count: for i = 0 .. n-1, r8 = data[i];
#        increment the 64-bit counter at hist + 8*r8.
#     3. Return.
#   Edge cases:
#     - n and nbins are at least 1; each loop runs at least once.
#     - Every data value is in [0, nbins-1], so hist + 8*value is
#       always in bounds; no bounds check needed.
#     - Repeated values increment the same counter repeatedly.
#   No vector instructions: the counting loop uses data-dependent
#   addresses, handled with scalar 64-bit memory increments.

    .text

    .globl histogram
    .type  histogram, @function

histogram:
    # ------------------------------------------------------------------
    # Loop 1: clear all nbins counters in hist
    # ------------------------------------------------------------------
    xorl    %eax, %eax              # b = 0
.Lclear_loop:
    cmpq    %rdx, %rax              # compare b with nbins
    jge     .Lclear_done            # if b >= nbins, clearing is finished
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    incq    %rax                    # b++
    jmp     .Lclear_loop
.Lclear_done:

    # ------------------------------------------------------------------
    # Loop 2: histogram the data
    # ------------------------------------------------------------------
    xorl    %eax, %eax              # i = 0
.Lcount_loop:
    cmpq    %rdi, %rax              # compare i with n
    jge     .Ldone                  # if i >= n, all data processed
    movq    (%rsi,%rax,8), %r8      # r8 = data[i]
    incq    (%rcx,%r8,8)            # hist[data[i]]++
    incq    %rax                    # i++
    jmp     .Lcount_loop
.Ldone:
    ret

    .size histogram, . - histogram

    # No other sections or functions needed.

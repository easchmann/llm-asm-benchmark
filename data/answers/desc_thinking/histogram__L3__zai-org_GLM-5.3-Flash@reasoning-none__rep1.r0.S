# histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   rdi = n       (number of elements in data, >= 1)
#   rsi = data    (pointer to n signed 64-bit values in [0, nbins-1])
#   rdx = nbins   (number of output bins, >= 1)
#   rcx = hist    (pointer to nbins output counters, contents undefined)
#
# Result: hist[v] = number of occurrences of value v in data.
#
# Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11) are used,
# so no callee-saved registers need to be spilled.

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        # Keep the arguments we still need after the zeroing pass.
        # (rdi and rcx are about to be clobbered; rsi survives untouched.)
        movq    %rdi, %r10              # r10 = n
        movq    %rcx, %r9               # r9  = hist base pointer

        # ---- zero the histogram: nbins qwords at hist ----
        movq    %rcx, %rdi              # rdi = destination
        movq    %rdx, %rcx              # rcx = count for rep stosq
        xorl    %eax, %eax              # rax = 0 (fill value)
        rep     stosq                   # zero nbins*8 bytes (DF is clear per ABI)

        # ---- counting phase ----
        # rsi = data cursor, r9 = hist base, r10 = n
        movq    %r10, %rax              # rax = n
        movq    %r10, %r11
        andq    $3, %r11                # r11 = leftover elements after full 4-blocks
        shrq    $2, %rax                # rax = number of 4-element blocks
        je      .Ltail                  # n < 4 -> go straight to the tail

        .p2align 4
.Lblock:                                # process 4 elements per iteration
        movq    0(%rsi), %r8
        incq    (%r9,%r8,8)
        movq    8(%rsi), %r8
        incq    (%r9,%r8,8)
        movq    16(%rsi), %r8
        incq    (%r9,%r8,8)
        movq    24(%rsi), %r8
        incq    (%r9,%r8,8)
        addq    $32, %rsi
        subq    $1, %rax
        jne     .Lblock

.Ltail:
        testq   %r11, %r11
        je      .Ldone
.Ltail_loop:                            # process remaining 1-3 elements
        movq    (%rsi), %r8
        incq    (%r9,%r8,8)
        addq    $8, %rsi
        subq    $1, %r11
        jne     .Ltail_loop

.Ldone:
        ret

        .size   histogram, .-histogram

# Mark the stack as non-executable (avoids linker warnings).
        .section .note.GNU-stack,"",@progbits

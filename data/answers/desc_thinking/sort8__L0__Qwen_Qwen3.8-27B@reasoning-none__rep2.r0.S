    .globl sort8
    .text
    .p2align 4

sort8:
    # n is in %rdi, a is in %rsi
    # We need to process n/8 groups of 8 longs
    # For each group, we perform 19 comparator stages

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n
    # %rsi = a

    # Compute number of groups: n / 8
    movq    %rdi, %r14
    shrq    $3, %r14          # r14 = n / 8 = number of groups

    # Loop over groups
    movq    %rsi, %r12        # r12 = current pointer to a[g]
    # Outer loop: for each group
    # We'll use r13 as group index counter, starting at 0, going to r14

    # Actually, let me restructure:
    # r12 = pointer to current group
    # r14 = number of remaining groups
    # For each group, do 19 comparator steps

    # We'll unroll the 19 comparators.
    # Each comparator: load two values, compare, conditionally swap, store back.

    # Let's define a macro-like approach using labels.

outer_loop:
    cmpq    $0, %r14
    je      .done

    # r12 points to the current group of 8 longs
    # v[i] is at r12 + i*8

    # Comparator 0: NET[0] = {0, 1}
    # lo = v[0], hi = v[1]
    movq    (%r12), %rax       # v[0]
    movq    8(%r12), %rcx      # v[1]
    cmpq    %rcx, %rax
    jle     .c0_done
    movq    %rcx, (%r12)       # v[0] = hi
    movq    %rax, 8(%r12)      # v[1] = lo
.c0_done:

    # Comparator 1: NET[1] = {2, 3}
    movq    16(%r12), %rax     # v[2]
    movq    24(%r12), %rcx     # v[3]
    cmpq    %rcx, %rax
    jle     .c1_done
    movq    %rcx, 16(%r12)
    movq    %rax, 24(%r12)
.c1_done:

    # Comparator 2: NET[2] = {4, 5}
    movq    32(%r12), %rax     # v[4]
    movq    40(%r12), %rcx     # v[5]
    cmpq    %rcx, %rax
    jle     .c2_done
    movq    %rcx, 32(%r12)
    movq    %rax, 40(%r12)
.c2_done:

    # Comparator 3: NET[3] = {6, 7}
    movq    48(%r12), %rax     # v[6]
    movq    56(%r12), %rcx     # v[7]
    cmpq    %rcx, %rax
    jle     .c3_done
    movq    %rcx, 48(%r12)
    movq    %rax, 56(%r12)
.c3_done:

    # Comparator 4: NET[4] = {0, 2}
    movq    (%r12), %rax       # v[0]
    movq    16(%r12), %rcx     # v[2]
    cmpq    %rcx, %rax
    jle     .c4_done
    movq    %rcx, (%r12)
    movq    %rax, 16(%r12)
.c4_done:

    # Comparator 5: NET[5] = {1, 3}
    movq    8(%r12), %rax      # v[1]
    movq    24(%r12), %rcx     # v[3]
    cmpq    %rcx, %rax
    jle     .c5_done
    movq    %rcx, 8(%r12)
    movq    %rax, 24(%r12)
.c5_done:

    # Comparator 6: NET[6] = {4, 6}
    movq    32(%r12), %rax     # v[4]
    movq    48(%r12), %rcx     # v[6]
    cmpq    %rcx, %rax
    jle     .c6_done
    movq    %rcx, 32(%r12)
    movq    %rax, 48(%r12)
.c6_done:

    # Comparator 7: NET[7] = {5, 7}
    movq    40(%r12), %rax     # v[5]
    movq    56(%r12), %rcx     # v[7]
    cmpq    %rcx, %rax
    jle     .c7_done
    movq    %rcx, 40(%r12)
    movq    %rax, 56(%r12)
.c7_done:

    # Comparator 8: NET[8] = {1, 2}
    movq    8(%r12), %rax      # v[1]
    movq    16(%r12), %rcx     # v[2]
    cmpq    %rcx, %rax
    jle     .c8_done
    movq    %rcx, 8(%r12)
    movq    %rax, 16(%r12)
.c8_done:

    # Comparator 9: NET[9] = {5, 6}
    movq    40(%r12), %rax     # v[5]
    movq    48(%r12), %rcx     # v[6]
    cmpq    %rcx, %rax
    jle     .c9_done
    movq    %rcx, 40(%r12)
    movq    %rax, 48(%r12)
.c9_done:

    # Comparator 10: NET[10] = {0, 4}
    movq    (%r12), %rax       # v[0]
    movq    32(%r12), %rcx     # v[4]
    cmpq    %rcx, %rax
    jle     .c10_done
    movq    %rcx, (%r12)
    movq    %rax, 32(%r12)
.c10_done:

    # Comparator 11: NET[11] = {3, 7}
    movq    24(%r12), %rax     # v[3]
    movq    56(%r12), %rcx     # v[7]
    cmpq    %rcx, %rax
    jle     .c11_done
    movq    %rcx, 24(%r12)
    movq    %rax, 56(%r12)
.c11_done:

    # Comparator 12: NET[12] = {1, 5}
    movq    8(%r12), %rax      # v[1]
    movq    40(%r12), %rcx     # v[5]
    cmpq    %rcx, %rax
    jle     .c12_done
    movq    %rcx, 8(%r12)
    movq    %rax, 40(%r12)
.c12_done:

    # Comparator 13: NET[13] = {2, 6}
    movq    16(%r12), %rax     # v[2]
    movq    48(%r12), %rcx     # v[6]
    cmpq    %rcx, %rax
    jle     .c13_done
    movq    %rcx, 16(%r12)
    movq    %rax, 48(%r12)
.c13_done:

    # Comparator 14: NET[14] = {1, 4}
    movq    8(%r12), %rax      # v[1]
    movq    32(%r12), %rcx     # v[4]
    cmpq    %rcx, %rax
    jle     .c14_done
    movq    %rcx, 8(%r12)
    movq    %rax, 32(%r12)
.c14_done:

    # Comparator 15: NET[15] = {3, 6}
    movq    24(%r12), %rax     # v[3]
    movq    48(%r12), %rcx     # v[6]
    cmpq    %rcx, %rax
    jle     .c15_done
    movq    %rcx, 24(%r12)
    movq    %rax, 48(%r12)
.c15_done:

    # Comparator 16: NET[16] = {2, 4}
    movq    16(%r12), %rax     # v[2]
    movq    32(%r12), %rcx     # v[4]
    cmpq    %rcx, %rax
    jle     .c16_done
    movq    %rcx, 16(%r12)
    movq    %rax, 32(%r12)
.c16_done:

    # Comparator 17: NET[17] = {3, 5}
    movq    24(%r12), %rax     # v[3]
    movq    40(%r12), %rcx     # v[5]
    cmpq    %rcx, %rax
    jle     .c17_done
    movq    %rcx, 24(%r12)
    movq    %rax, 40(%r12)
.c17_done:

    # Comparator 18: NET[18] = {3, 4}
    movq    24(%r12), %rax     # v[3]
    movq    32(%r12), %rcx     # v[4]
    cmpq    %rcx, %rax
    jle     .c18_done
    movq    %rcx, 24(%r12)
    movq    %rax, 32(%r12)
.c18_done:

    # Next group
    addq    $64, %r12          # advance to next group of 8 longs (8*8=64 bytes)
    decq    %r14
    jmp     outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits

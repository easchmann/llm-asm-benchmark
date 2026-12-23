# void prefix_sum(long n, const long *a, long *out)
# Computes the prefix sums of a[] into out[].
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = a
#   rdx = out
#
# Strategy: a simple scalar loop. The running sum is kept in %rax;
# each element of a[] is added to it and the result stored into out[].
# This works for any n >= 1 with no vector-width alignment constraints.

        .text
        .globl prefix_sum
        .type  prefix_sum, @function

prefix_sum:
        # Handle out[0] = a[0] first.
        movq    (%rsi), %rax            # running sum = a[0]
        movq    %rax, (%rdx)

        # Remaining iterations: n - 1.  (n >= 1 is guaranteed.)
        movq    %rdi, %rcx
        subq    $1, %rcx
        jz      .Ldone                  # n == 1: nothing left to do

        # Advance pointers past the first element.
        leaq    8(%rsi), %rsi
        leaq    8(%rdx), %rdx

.Lloop:
        addq    (%rsi), %rax            # running sum += a[i]
        movq    %rax, (%rdx)            # out[i] = running sum
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Lloop

.Ldone:
        ret

        .size prefix_sum, .-prefix_sum

# Non-executable stack note for modern linkers.
        .section .note.GNU-stack,"",@progbits

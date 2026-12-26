# void prefix_sum(long n, const long *a, long *out)
#
# Computes a running (inclusive) prefix sum:
#   out[i] = a[0] + a[1] + ... + a[i]   for i = 0 .. n-1
#
# System V AMD64 calling convention:
#   rdi = n   (number of elements, >= 1)
#   rsi = a   (const long *, source array)
#   rdx = out (long *, destination array, output only, non-overlapping)
#
# Assembled with GNU as, AT&T syntax, for x86-64 Linux.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # --- Handle the first element ---------------------------------------
    # rax will hold the running sum; start with a[0].
    movq    (%rsi), %rax            # rax = a[0]
    movq    %rax, (%rdx)            # out[0] = a[0]

    # --- Iterate over the remaining elements -----------------------------
    # rcx = current index i, starting at 1. Since n >= 1, out[0] is
    # already stored; if n == 1 we are done immediately.
    movq    $1, %rcx                # i = 1
    cmpq    %rdi, %rcx
    jae     .Ldone                  # n == 1 -> nothing left to do

    # Main loop, unrolled by 2:
    #   iteration body A handles element rcx
    #   iteration body B handles element rcx+1 (if it exists)
    .p2align 4
.Lloop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum

    leaq    1(%rcx), %r9            # j = i + 1
    cmpq    %rdi, %r9
    jae     .Ldone                  # j == n -> all elements stored

    addq    (%rsi,%r9,8), %rax      # sum += a[j]
    movq    %rax, (%rdx,%r9,8)      # out[j] = sum

    leaq    1(%r9), %rcx            # i = j + 1
    cmpq    %rdi, %rcx
    jb      .Lloop                  # continue while i < n

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum

    # Mark stack as non-executable for modern linkers.
    .section .note.GNU-stack, "", @progbits

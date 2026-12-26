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
    mov     rax, [rsi]              # rax = a[0]
    mov     [rdx], rax              # out[0] = a[0]

    # --- Iterate over the remaining elements -----------------------------
    # rcx = current index i, starting at 1. Since n >= 1, out[0] is
    # already stored; if n == 1 we are done immediately.
    mov     rcx, 1                  # i = 1
    cmp     rcx, rdi
    jae     .Ldone                  # n == 1 -> nothing left to do

    # Main loop, software-pipelined / unrolled by 2:
    #   iteration body A handles element rcx
    #   iteration body B handles element rcx+1 (if it exists)
    .p2align 4
.Lloop:
    add     rax, [rsi + rcx*8]      # sum += a[i]
    mov     [rdx + rcx*8], rax      # out[i] = sum

    lea     r9, [rcx + 1]           # j = i + 1
    cmp     r9, rdi
    jae     .Ldone                  # j == n -> all elements stored

    add     rax, [rsi + r9*8]       # sum += a[j]
    mov     [rdx + r9*8], rax       # out[j] = sum

    lea     rcx, [r9 + 1]           # i = j + 1
    cmp     rcx, rdi
    jb      .Lloop                  # continue while i < n

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum

    # Mark stack as non-executable for modern linkers.
    .section .note.GNU-stack, "", @progbits

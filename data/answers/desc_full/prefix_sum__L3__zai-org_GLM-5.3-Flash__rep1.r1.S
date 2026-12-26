# void prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums of a[0..n-1] into out[0..n-1].
#
# Strategy (SSE2 only, guaranteed available on any x86-64 host):
#   - Process 2 elements per iteration with XMM registers:
#       xmm0 = [a0 a1]
#       add  [a0, 0]  -> [a0, a0+a1]           (2-lane inclusive scan)
#       add  carry    -> correct prefix sums
#     The running total across blocks is kept as a broadcast pair [c, c]
#     in xmm6; after storing a block, lane 1 is rebroadcast into xmm6.
#   - A possible final odd element is handled scalarily.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    pxor    %xmm6, %xmm6           # carry broadcast pair = [0, 0]

.Lpair_loop:
    cmp     $2, %rdi
    jb      .Ltail

    movdqu  (%rsi), %xmm0          # xmm0 = [a0 a1]
    pxor    %xmm1, %xmm1           # xmm1 = 0
    punpcklqdq %xmm0, %xmm1        # xmm1 = [a0, 0]
    paddq   %xmm1, %xmm0           # xmm0 = [a0, a0+a1]
    paddq   %xmm6, %xmm0           # xmm0 = [a0+c, a0+a1+c]  (final sums)

    movdqu  %xmm0, (%rdx)          # store both results

    punpckhqdq %xmm0, %xmm0        # broadcast lane 1 -> [t, t]
    movdqa  %xmm0, %xmm6           # new carry for next block

    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rdi
    jmp     .Lpair_loop

.Ltail:
    # 0 or 1 element remains
    test    %rdi, %rdi
    jz      .Ldone
    movq    %xmm6, %rax            # rax = running total so far
    add     (%rsi), %rax
    mov     %rax, (%rdx)
.Ldone:
    ret

    .size prefix_sum, . - prefix_sum

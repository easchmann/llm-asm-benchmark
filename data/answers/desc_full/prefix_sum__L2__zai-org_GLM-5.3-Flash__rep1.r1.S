# void prefix_sum(long n, const long *a, long *out)
# out_i = a_0 + a_1 + ... + a_i  (inclusive prefix sum)
#
# Strategy: process 4 elements per chunk using two 128-bit halves.
# For a pair [x0, x1] an inclusive 2-lane prefix is [x0, x0+x1],
# obtained by adding the pair shifted left by one 64-bit lane
# (zero filled) - achievable with plain SSE2 pslldq.
# Steps per chunk:
#   1. prefix the low pair  [t0,t1]  -> [t0, t0+t1]
#   2. prefix the high pair [t2,t3]  -> [t2, t2+t3]
#   3. add P = t0+t1 (carry of the low pair) to the high pair
#   4. add the running carry (sum of all previous elements)
#   5. store, then extract lane 3 as the new running carry
# Remaining 1..3 elements handled with a scalar tail loop.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    xor     %ecx, %ecx              # %rcx = running carry (sum of all previous elements)
    mov     %rdi, %rax              # %rax = number of elements left

.vector:
    cmp     $4, %rax
    jl      .tail

    movdqu  (%rsi), %xmm0           # xmm0 = [t0, t1]
    movdqu  16(%rsi), %xmm1         # xmm1 = [t2, t3]

    # --- prefix the low pair ---
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2               # [0, t0]
    paddq   %xmm2, %xmm0            # xmm0 = [t0, t0+t1]      (P is now in high qword)

    # --- build [0, P] where P = t0+t1 (high qword of xmm0) ---
    movdqa  %xmm0, %xmm2
    psrldq  $8, %xmm2               # [P, 0]
    pslldq  $8, %xmm2               # [0, P]

    # --- prefix the high pair ---
    movdqa  %xmm1, %xmm3
    pslldq  $8, %xmm3               # [0, t2]
    paddq   %xmm3, %xmm1            # xmm1 = [t2, t2+t3]
    paddq   %xmm2, %xmm1            # xmm1 = [t2, t0+t1+t2+t3]

    # --- add the running carry to both pairs ---
    movq    %rcx, %xmm4
    punpcklqdq %xmm4, %xmm4         # [c, c]
    paddq   %xmm4, %xmm0
    paddq   %xmm4, %xmm1

    movdqu  %xmm0, (%rdx)
    movdqu  %xmm1, 16(%rdx)

    # new carry = lane 3 (both qwords equal after punpckhqdq)
    punpckhqdq %xmm1, %xmm1         # [out3, out3]
    movq    %xmm1, %rcx

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rax
    jmp     .vector

.tail:
    test    %rax, %rax
    je      .done
    add     (%rsi), %rcx            # carry += a_i
    mov     %rcx, (%rdx)            # out_i = carry
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rax
    jmp     .tail

.done:
    ret

    .size   prefix_sum, . - prefix_sum

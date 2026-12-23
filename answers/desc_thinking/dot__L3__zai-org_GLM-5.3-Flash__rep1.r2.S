    .text
    .globl dot
    .type  dot, @function

# System V AMD64:
#   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
#
# Strategy:
#   The result must match a straightforward sequential accumulation
#     s = 0;  for i in 0..n-1:  s += x[i] * y[i];
#   bit for bit.  Any vectorized reduction (multiple accumulators,
#   pairwise summation) changes the rounding of intermediate sums and
#   can produce large absolute errors on data with big magnitudes,
#   which is why the previous SIMD version failed the tests.
#
#   Therefore each product is rounded to double (mulsd) and added to
#   the single accumulator in natural order (addsd), exactly as the
#   scalar reference does.  No FMA is used, so each step rounds the
#   way a non-FMA compiled `s += x[i]*y[i]` rounds.
#
# Registers used:
#   %rcx  - remaining element count
#   %rsi  - x pointer (advanced by 8 per element)
#   %rdx  - y pointer (advanced by 8 per element)
#   %xmm0 - running accumulator (also the return value)
#   %xmm1 - scratch (current product)
# All of these are caller-saved in the System V ABI, so no callee-saved
# state is touched and no stack frame is needed.
dot:
    xorpd    %xmm0, %xmm0               # acc = +0.0 (same as C `double acc = 0.0;`)
    movq     %rdi, %rcx                 # rcx = n

.Lloop:
    movsd    (%rsi), %xmm1              # xmm1 = x[i]
    mulsd    (%rdx), %xmm1              # xmm1 = x[i] * y[i]   (rounded to double)
    addsd    %xmm1, %xmm0               # acc += product       (rounded to double)
    addq     $8, %rsi
    addq     $8, %rdx
    subq     $1, %rcx
    jne      .Lloop

    ret

    .size dot, .-dot

# No vzeroupper is needed: this version never touches ymm registers.
# No calls, no stack usage, loops over the exact runtime size n (>= 1).

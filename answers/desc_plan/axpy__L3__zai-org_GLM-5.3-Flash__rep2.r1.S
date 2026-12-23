# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i]
# GNU assembler, AT&T syntax, System V x86-64.
# AVX for the 4-wide vector loop, SSE2 scalar for the tail.
# No AVX-512, no calls, no callee-saved registers touched.

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

    # Step A: split n into tail count (n & 3) and vector trip count (n >> 2)
    movq   %rdi, %r10            # r10 = n (scratch copy)
    andq   $3, %rdi              # rdi = tail count (n mod 4), 0..3
    shrq   $2, %r10              # r10 = floor(n / 4)

    # Step B: scalar tail loop over the first (n mod 4) elements
    testq  %rdi, %rdi
    je     .Lvec_check
.Ltail:
    movsd  (%rsi), %xmm1         # xmm1 = x[i]
    mulsd  %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd  (%rdx), %xmm1         # xmm1 = a * x[i] + y[i]
    movsd  %xmm1, (%rdx)         # y[i] = result
    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rdi
    jne    .Ltail

    # Step C: check the vector trip count BEFORE the loop body;
    # a do-while shape here would run one iteration even for n < 4
    # and touch 32 bytes past the end of the arrays.
.Lvec_check:
    testq  %r10, %r10
    je     .Ldone

    # Broadcast a into all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Step D: main 4-wide AVX loop over the remaining 4*(n/4) elements
.Lvector:
    vmovupd (%rsi), %ymm1        # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1  # xmm: ymm1 = ymm1 * broadcast(a)
    vaddpd  (%rdx), %ymm1, %ymm1 # ymm1 += 4 doubles from y
    vmovupd %ymm1, (%rdx)        # store 4 results back to y
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r10
    jne     .Lvector

.Ldone:
    # Step E: clear stale YMM state and return
    vzeroupper
    ret
    .size axpy, .-axpy

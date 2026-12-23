# void scal(long n, double a, double *x)
# x[i] = a * x[i], in place. AT&T syntax, System V x86-64, AVX.

    .text
    .globl  scal
    .p2align 4
scal:
    # Arguments: n = RDI, a = XMM0 (low double), x = RSI
    # Broadcast the scalar multiplier to all 4 lanes of YMM0.
    vbroadcastsd %xmm0, %ymm0

    # Main vector loop: process 4 doubles per iteration while n >= 4
    movq    %rdi, %rcx              # RCX = n
    shrq    $2, %rcx                # RCX = number of full 4-element blocks
    jz      .Ltail                  # n < 4: skip main loop

.Lvec:
    vmovupd (%rsi), %ymm1          # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1    # multiply by broadcast of a
    vmovupd %ymm1, (%rsi)          # store back
    addq    $32, %rsi               # advance pointer by 4 doubles
    decq    %rcx
    jne     .Lvec

.Ltail:
    # Remaining elements: r = n & 3 (0..3). RSI already points at the
    # first unprocessed element. Scalar loop handles them (max 3 iterations).
    andq    $3, %rdi                # RDI = r
    jz      .Ldone                  # n divisible by 4: nothing left

.Lscalar:
    vmovsd  (%rsi), %xmm1           # load scalar double
    vmulsd  %xmm0, %xmm1, %xmm1     # multiply by a (low lane of broadcast)
    vmovsd  %xmm1, (%rsi)           # store back
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalties in caller
    ret

    .size   scal, .-scal

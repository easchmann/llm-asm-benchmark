# scal(long n, double a, double *x)
# n in RDI, a in XMM0, x in RSI
# Computes x[i] = a * x[i] for i in [0, n).
# AVX (256-bit) main loop, VEX-encoded scalar tail. No calls, leaf function.
# Uses the 128-byte red zone for the single spill slot of a.

    .text
    .globl  scal
    .type   scal, @function

scal:
    # ---- Spill a and broadcast it to all lanes of YMM1 --------------------
    vmovsd  %xmm0, -8(%rsp)          # store a into the red zone
    vbroadcastsd -8(%rsp), %ymm1     # YMM1 = {a, a, a, a}

    # ---- Compute loop counts ----------------------------------------------
    # RDX = n & 3   (tail count, 0..3)
    # RAX = n >> 2  (number of full 4-double blocks)
    movq    %rdi, %rax               # RAX = n
    movq    %rdi, %rdx               # RDX = n
    andq    $3, %rdx                 # RDX = tail count (n mod 4)
    shrq    $2, %rax                 # RAX = block count (floor(n/4))

    # ---- Main vector loop: 4 doubles per iteration -------------------------
    testq   %rax, %rax               # guard: skip loop when there are no blocks
    jz      .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm2            # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2      # multiply by {a,a,a,a}
    vmovupd %ymm2, (%rsi)            # store back in place
    addq    $32, %rsi                # advance by 4 doubles
    decq    %rax
    jnz     .Lvec_loop

    # ---- Scalar tail loop: 1 double per iteration (0..3 iterations) --------
.Ltail:
    # Note: the scalar a is still resident in XMM1 (low lane of the
    # broadcast), so we must NOT overwrite it with the result; use a
    # scratch XMM register for the product instead.
    testq   %rdx, %rdx               # guard: skip when n was a multiple of 4
    jz      .Ldone
.Ltail_loop:
    vmulsd  (%rsi), %xmm1, %xmm2     # XMM2 = a * x[i]
    vmovsd  %xmm2, (%rsi)            # store back in place
    addq    $8, %rsi                 # advance by one double
    decq    %rdx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                       # clear upper YMM halves before returning
    ret

    .size   scal, .-scal

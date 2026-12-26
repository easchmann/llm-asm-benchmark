# void scal(long n, double a, double *x)
#   x[i] <- a * x[i]  for i = 0 .. n-1
#
# System V AMD64 calling convention:
#   n -> rdi (long, >= 1)
#   a -> xmm0 (double)
#   x -> rsi (double*, in-place input/output)
#
# Strategy: AVX vector loop, 4 doubles per ymm register (unaligned loads/stores,
# so no alignment assumption on x), followed by a scalar loop for the
# remainder (n % 4) elements.

    .text
    .globl  scal
    .type   scal, @function

scal:
    # Save the loop counter in a scratch register that is free to clobber
    # under the SysV ABI (rax, rcx, rdx, rsi, rdi, r8-r11).
    movq    %rdi, %rax              # rax = n (remaining element count)

    # Broadcast the scalar multiplier a into all lanes of a ymm register.
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [a, a, a, a]

    # ---- vectorized loop: 4 doubles per iteration ----
    cmpq    $4, %rax
    jb      .Ltail                  # fewer than 4 elements left

.Lvec:
    vmovupd (%rsi), %ymm2           # load 4 unaligned doubles
    vmulpd  %ymm1, %ymm2, %ymm2     # multiply by a in all 4 lanes
    vmovupd %ymm2, (%rsi)           # store back in place
    addq    $32, %rsi               # advance x by 4 doubles
    subq    $4, %rax                # n -= 4
    cmpq    $4, %rax
    jae     .Lvec                   # continue while n >= 4

    # ---- scalar loop for the remaining 0..3 elements ----
.Ltail:
    testq   %rax, %rax
    je      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm2           # load one double
    vmulsd  %xmm1, %xmm2, %xmm2     # multiply by a (lane 0 of ymm1 == a)
    vmovsd  %xmm2, (%rsi)           # store back in place
    addq    $8, %rsi
    decq    %rax
    jne     .Ltail_loop

.Ldone:
    vzeroupper                      # clear upper ymm bits before returning
    ret

    .size   scal, .-scal

# axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
#
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx.
# Uses only caller-saved registers; no stack frame needed.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast the scalar a to all four lanes of ymm0.
    # (The low lane of ymm0 still equals a, so it can be reused
    # for the scalar cleanup loop as well.)
    vbroadcastsd    %xmm0, %ymm0

    # rax = n & -4  (i.e. n rounded down to a multiple of 4):
    # the element index one past the end of the vector part.
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = element index i, starting at 0.
    xorl    %ecx, %ecx

    # ------------------------------------------------------------------
    # Vector loop: process 4 doubles per iteration while i < rax.
    # Loads/stores are unaligned (only 8-byte alignment guaranteed).
    # ------------------------------------------------------------------
.Lvec_loop:
    cmpq    %rax, %rcx          # i < n & -4 ?
    jae     .Lvec_done
    vmovupd (%rsi,%rcx,8), %ymm1        # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)        # y[i..i+3] = result
    addq    $4, %rcx
   jmp     .Lvec_loop
.Lvec_done:

    # ------------------------------------------------------------------
    # Scalar loop: handle the last n mod 4 elements, one at a time,
    # while i < n. VEX-encoded scalar instructions only.
    # ------------------------------------------------------------------
.Lscal_loop:
    cmpq    %rdi, %rcx          # i < n ?
    jae     .Lscal_done
    vmovsd  (%rsi,%rcx,8), %xmm1        # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # y[i] = result
    incq    %rcx
    jmp     .Lscal_loop
.Lscal_done:

    vzeroupper
    ret
    .size axpy, .-axpy

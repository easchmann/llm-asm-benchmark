# ---------------------------------------------------------------------------
#  void axpy(long n, double a, const double *x, double *y);
#
#      y[i] = a * x[i] + y[i]     for i = 0 .. n-1
#
#  System V AMD64 ABI:  n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
#
#  * AVX/AVX2 only, no AVX-512. No calls, no stack frame.
#  * Main loop: 4 doubles per iteration, unaligned-safe 256-bit accesses.
#  * Tail (1..3 leftover elements): AVX VMASKMOVPD with a small opmask table;
#    masked-off lanes are never loaded nor stored (no out-of-bounds touch).
#    Safety of the masked tail also relies only on x and y being disjoint.
# ---------------------------------------------------------------------------
        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        testq   %rdi, %rdi               # defensive: n <= 0 -> nothing to do
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0        # ymm0 = { a, a, a, a }   (AVX2)

        movq    %rdi, %rcx
        shrq    $2, %rcx                 # rcx = n / 4   (full 4-element blocks)
        movq    %rdi, %r8
        andq    $3, %r8                  # r8  = n % 4   (tail elements 0..3)
        shlq    $5, %r8                  # r8  = (n % 4) * 32  (byte offset)
        leaq    .Lmasks(%rip), %r9

.Lmain_loop:
        testq   %rcx, %rcx
        je      .Ltail

.Lmain_loop_body:
        vmovupd (%rsi), %ymm1            # x[i .. i+3]
        vmulpd  %ymm0, %ymm1, %ymm1      #       * a
        vaddpd  (%rdx), %ymm1, %ymm1     #       + y
        vmovupd %ymm1, (%rdx)            #       -> y
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lmain_loop_body

.Ltail:
        testq   %r8, %r8
        je      .Ldone                   # n was a multiple of 4

        vmovupd    -32(%r9,%r8), %ymm2   # opmask: lanes 0..tail-1 all-ones
        vmaskmovpd (%rsi), %ymm2, %ymm3  # masked load of x (inactive -> 0)
        vmulpd     %ymm0, %ymm3, %ymm3  # a * x (inactive lanes stay 0)
        vmaskmovpd (%rdx), %ymm2, %ymm4  # masked load of y (inactive -> 0)
        vaddpd     %ymm4, %ymm3, %ymm3  # y + a*x on active lanes
        vmaskmovpd %ymm3, %ymm2, (%rdx)  # masked store: only active lanes written

.Ldone:
        vzeroupper
        ret
        .size axpy, .-axpy

# ---- opmask table for the 1..3 element tail --------------------------------
# VMASKMOVPD uses bit 63 (the sign bit) of each 64-bit lane, so a lane is
# active iff its quadword is -1 (all ones).
        .section .rodata
        .p2align 5
.Lmasks:
        .quad   -1,  0,  0,  0           # 1 active lane
        .quad   -1, -1,  0,  0           # 2 active lanes
        .quad   -1, -1, -1,  0           # 3 active lanes

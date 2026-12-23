# nrm2(long n, const double *x) -- x86-64, GNU as, AT&T syntax, System V ABI
#
# Returns sqrt(sum_{i=0}^{n-1} x[i]*x[i]) computed as a plain (unscaled) sum of
# squares.  No function calls, no stack usage, no callee-saved registers touched.
#
# Register map:
#   %rax  running byte pointer p (starts at %rsi)
#   %rcx  remaining byte count b = 8*n, decremented by the loop strides
#   %ymm0..%ymm3  four lane-wise accumulators (16-double block / 4-double loop)
#   %ymm5         tail accumulator (zero in the lanes that the tails do not fill)
#   %ymm8..%ymm11 load scratch
#
# NOTE (deviation from the plan): the tail accumulates into a *separate*
# accumulator %ymm5 instead of directly into %ymm0.  A VEX.128 packed add would
# zero bits 255:128 of its destination and would therefore destroy lanes 2 and 3
# of %ymm0.  Accumulating the 0..3 remaining elements in a zeroed %ymm5 with
# 128-bit ops and folding it in with a full 256-bit `vaddpd` is exact and safe.

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        movq    %rdi, %rcx          # rcx = n
        shlq    $3, %rcx            # rcx = 8*n  (byte count of the array)
        movq    %rsi, %rax          # rax = byte pointer into x

        # Zero the accumulators.
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # ---------------------------------------------------------------
        # Block loop: 4 * 4 doubles = 16 doubles = 128 bytes per iteration
        # ---------------------------------------------------------------
        .p2align 4
.Lblk:
        cmpq    $128, %rcx
        jb      .Lvec
        vmovupd   0(%rax), %ymm8
        vmovupd  32(%rax), %ymm9
        vmovupd  64(%rax), %ymm10
        vmovupd  96(%rax), %ymm11
        vmulpd   %ymm8,  %ymm8,  %ymm8
        vmulpd   %ymm9,  %ymm9,  %ymm9
        vmulpd   %ymm10, %ymm10, %ymm10
        vmulpd   %ymm11, %ymm11, %ymm11
        vaddpd   %ymm8,  %ymm0, %ymm0
        vaddpd   %ymm9,  %ymm1, %ymm1
        vaddpd   %ymm10, %ymm2, %ymm2
        vaddpd   %ymm11, %ymm3, %ymm3
        addq    $128, %rax
        subq    $128, %rcx
        jmp     .Lblk

        # ---------------------------------------------------------------
        # Vector loop: 1 * 4 doubles = 32 bytes per iteration (0..3 times)
        # ---------------------------------------------------------------
        .p2align 4
.Lvec:
        cmpq    $32, %rcx
        jb      .Ltail
        vmovupd  (%rax), %ymm8
        vmulpd   %ymm8, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0
        addq    $32, %rax
        subq    $32, %rcx
        jmp     .Lvec

        # ---------------------------------------------------------------
        # Tail: %rcx is now 8*(n mod 4), i.e. 0, 8, 16 or 24 bytes left.
        #   bit 16 set -> 2 elements left (128-bit load)
        #   bit  8 set -> 1 element left (64-bit load)
        # Every load reads exactly the remaining elements; nothing is read
        # past &x[n-1].
        # ---------------------------------------------------------------
.Ltail:
        vxorpd  %ymm5, %ymm5, %ymm5     # tail accumulator (lanes 0..1 used)

        testq   $16, %rcx
        jz      .Ltail1
        vmovupd (%rax), %xmm8           # 2 doubles, upper lanes zeroed
        vmulpd  %xmm8, %xmm8, %xmm8
        vaddpd  %xmm8, %xmm5, %xmm5     # harmless: zeros added into lane 1
        addq    $16, %rax

.Ltail1:
        testq   $8, %rcx
        jz      .Lsum
        vmovsd  (%rax), %xmm8           # 1 double, registers' other lanes = 0
        vmulpd  %xmm8, %xmm8, %xmm8     # [x*x, 0.0]
        vaddpd  %xmm8, %xmm5, %xmm5

        # ---------------------------------------------------------------
        # Final reduction: ymm = ymm0+ymm1+ymm2+ymm3+ymm5  ->  4 lane sums
        # ---------------------------------------------------------------
.Lsum:
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0     # 4 partial sums in the lanes

        vextractf128 $1, %ymm0, %xmm8   # high two lanes
        vaddpd  %xmm8, %xmm0, %xmm0     # now [s01, s23, 0, 0]
        vhaddpd %xmm0, %xmm0, %xmm0     # now [s, s, 0, 0]

        vsqrtsd %xmm0, %xmm0, %xmm0     # return value in %xmm0
        vzeroupper
        ret
        .size nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits

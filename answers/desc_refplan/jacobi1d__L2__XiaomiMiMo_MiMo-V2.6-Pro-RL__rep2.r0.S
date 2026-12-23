#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# A "half step" computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for
# 1 <= i <= n-2.  A full step is one half step A -> B followed by one half
# step B -> A, hence 2 * tsteps half steps in total.  After every half step
# the source and destination pointers are swapped, so after an even number
# of half steps the pointers are back at A and B.
#
# Each half step is done in two phases over the interior points 1..n-2:
#   - a vector phase (AVX, 256 bit) handling points 1 .. ((n-2) & ~3),
#   - a scalar tail for the remaining interior points.
# Vector and scalar use the very same operation order
# ((a + b) + c) / 3.0, so both produce bit-identical results.
#
# Only caller-saved registers are used; nothing is saved and no function is
# called.
#

        .text
        .p2align 5
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # ---- guard against degenerate inputs (not required by the spec) --
        test    %rdi, %rdi              # tsteps == 0 -> nothing to do
        jz      .Ldone
        cmp     $3, %rsi                # n < 3 -> no interior points
        jb      .Ldone

        add     %rdi, %rdi              # rdi = 2 * tsteps half steps

        vbroadcastsd .Lthree(%rip), %ymm2       # 3.0 in all four lanes

        lea     -2(%rsi), %r10          # n - 2 (number of interior points)
        and     $-4, %r10               # ((n - 2) & ~3)
        lea     1(%r10), %r8            # exclusive end of the vector phase
        lea     -1(%rsi), %r9           # n - 1, exclusive end of the interior

        mov     $1, %rax                # i = 1

        # ===== loop over the 2*tsteps half steps =========================
.Lhalf:
        # ---- vector phase: i = 1, 5, ... < r8 -------------------------
        cmp     %r8, %rax
        jae     .Lscalar
.Lvec:
        # lane j of the three loads is src[i-1+j], src[i+j], src[i+1+j]
        vmovupd -8(%rdx,%rax,8), %ymm0          # src[i-1 .. i+2]
        vmovupd (%rdx,%rax,8), %ymm1            # src[i   .. i+3]
        vmovupd 8(%rdx,%rax,8), %ymm3           # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0             # / 3.0
        vmovupd %ymm0, (%rcx,%rax,8)            # dst[i .. i+3]
        add     $4, %rax
        cmp     %r8, %rax
        jb      .Lvec

        # ---- scalar tail: i = r8 .. n-2 --------------------------------
.Lscalar:
        cmp     %r9, %rax
        jae     .Lswap
.Lsca:
        vmovsd  -8(%rdx,%rax,8), %xmm0          # src[i-1]
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     #   + src[i]
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    #   + src[i+1]
        vdivsd  %xmm2, %xmm0, %xmm0             #   / 3.0
        vmovsd  %xmm0, (%rcx,%rax,8)            # dst[i]
        inc     %rax
        cmp     %r9, %rax
        jb      .Lsca

        # ---- finish the half step: swap src/dst, next half step --------
.Lswap:
        xchg    %rdx, %rcx
        mov     $1, %rax                        # i = 1 again
        dec     %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        # ---- constant --------------------------------------------------
        .section .rodata
        .align 8
.Lthree:
        .double 3.0

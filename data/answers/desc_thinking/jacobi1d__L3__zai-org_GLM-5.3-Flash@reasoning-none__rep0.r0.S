# =============================================================================
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 ABI:     rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Reference computation (done in place, A and B do not overlap):
#     for (t = 0; t < tsteps; t++) {
#         for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#         for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#     }
# A[0], A[n-1], B[0], B[n-1] are never written.
#
# Both sweeps are vectorized: AVX (VEX-encoded, 4 doubles per iteration)
# when the CPU and OS provide YMM state at runtime, otherwise a plain
# SSE2 version (2 doubles per iteration) is used.  Both variants keep the
# scalar summation order (a + b) + c and perform one exact IEEE division
# by 3.0, so they are bit-identical to the scalar reference above.
#
# GNU assembler (AT&T syntax).  Uses only SSE2/AVX; no AVX-512, no calls.
# =============================================================================

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4

# -----------------------------------------------------------------------------
# SWEEP avx, src, dst -- one full stencil sweep.
#
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
#
#   avx = 1 : VEX/ymm       (4 doubles per vector iteration)
#   avx = 0 : legacy SSE2   (2 doubles per vector iteration)
#   src     : register holding the source array base
#   dst     : register holding the destination array base
#
# A vector chunk for dst[i .. i+K-1] uses three overlapping loads of K
# doubles starting at src[i-1], src[i] and src[i+1] (byte offsets 0, 8, 16
# from the chunk base); total accesses stay within src[0 .. n-1] and
# dst[1 .. n-2].  The scalar remainder loop keeps the summation order of
# the C reference, so vector and scalar results are bitwise identical.
#
# xmm15/ymm15 hold 3.0 in every lane (loaded once by the caller) and are
# preserved.  Clobbers: rax, r8, rsi, rdx, xmm0, xmm1 (and ymm0..ymm2
# when avx = 1).  r12, r13, r14, r15 are left untouched.
# -----------------------------------------------------------------------------
        .macro SWEEP avx, src, dst
        movq    %r15, %rax              # r15 = n
        subq    $2, %rax                # m = n - 2  (number of interior cells)
        jle     .Lendsweep\@            # defensive: no interior cells
        movq    %rax, %r8               # m needed again for the remainder count
        movq    \src, %rsi              # rsi = src    ( == &src[i-1] for i = 1 )
        leaq    8(\dst), %rdx           # rdx = &dst[1]
.if \avx
        shrq    $2, %rax                # number of full 4-double chunks
.else
        shrq    $1, %rax                # number of full 2-double chunks
.endif
        je      .Lskipvec\@             # array too small for a vector chunk
        .p2align 4
.Lvec\@:
.if \avx
        vmovupd 0(%rsi), %ymm0          # src[i-1 .. i+2]
        vmovupd 8(%rsi), %ymm1          # src[i   .. i+3]
        vmovupd 16(%rsi), %ymm2         # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # src[i-1] + src[i]
        vaddpd  %ymm2, %ymm0, %ymm0     # + src[i+1]
        vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
        vmovupd %ymm0, (%rdx)           # dst[i .. i+3]
        addq    $32, %rsi
        addq    $32, %rdx
.else
        movupd  0(%rsi), %xmm0
        movupd  8(%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        divpd   %xmm15, %xmm0
        movupd  %xmm0, (%rdx)           # dst[i .. i+1]
        addq    $16, %rsi
        addq    $16, %rdx
.endif
        decq    %rax
        jne     .Lvec\@
.Lskipvec\@:
.if \avx
        andl    $3, %r8d                # m % 4 trailing elements
.else
        andl    $1, %r8d                # m % 2 trailing elements
.endif
        je      .Lendsweep\@
.Lscl\@:
.if \avx
        vmovsd  0(%rsi), %xmm0          # src[i-1]
        vmovsd  8(%rsi), %xmm1          # src[i]
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%rsi), %xmm1         # src[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)           # dst[i]
.else
        movsd   0(%rsi), %xmm0
        movsd   8(%rsi), %xmm1
        addsd   %xmm1, %xmm0
        movsd   16(%rsi), %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm15, %xmm0
        movsd   %xmm0, (%rdx)
.endif
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jne     .Lscl\@
.Lendsweep\@:
        .endm

# -----------------------------------------------------------------------------
# jacobi1d
# -----------------------------------------------------------------------------
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              # tsteps
        movq    %rsi, %r15              # n
        movq    %rdx, %r12              # A
        movq    %rcx, %r13              # B

        testq   %r14, %r14
        jle     .Lreturn                # tsteps <= 0: nothing to do

# ---- runtime dispatch: use the ymm path only if the CPU reports AVX and
#      the OS has enabled the YMM portion of XSAVE; else use plain SSE2. ----
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       # OSXSAVE (bit 27) | AVX (bit 28)
        cmpl    $0x18000000, %ecx
        jne     .Lsse_path
        xorl    %ecx, %ecx
        .byte   0x0f, 0x01, 0xd0        # xgetbv: XCR0 -> edx:eax
        andl    $0x6, %eax              # XMM state (bit 1) | YMM state (bit 2)
        cmpl    $0x6, %eax
        jne     .Lsse_path

# ---- AVX path: 4 doubles per iteration --------------------------------------
        vbroadcastsd .Ldiv3(%rip), %ymm15   # ymm15 = {3.0, 3.0, 3.0, 3.0}
.Lavx_tstep:
        SWEEP   1, %r12, %r13           # B[1..n-2] <- stencil over A
        SWEEP   1, %r13, %r12           # A[1..n-2] <- stencil over updated B
        decq    %r14
        jne     .Lavx_tstep
        vzeroupper
        jmp     .Lreturn

# ---- SSE2 path: 2 doubles per iteration -------------------------------------
.Lsse_path:
        movups  .Ldiv3(%rip), %xmm15    # xmm15 = {3.0, 3.0}
.Lsse_tstep:
        SWEEP   0, %r12, %r13
        SWEEP   0, %r13, %r12
        decq    %r14
        jne     .Lsse_tstep

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

# -----------------------------------------------------------------------------
        .section .rodata
        .align  16
.Ldiv3:                                 # the divisor 3.0 (IEEE double)
        .double 3.0
        .double 3.0

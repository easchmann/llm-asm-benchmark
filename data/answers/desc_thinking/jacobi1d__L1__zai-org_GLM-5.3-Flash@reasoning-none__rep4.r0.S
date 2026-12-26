# ---------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# 1-D Jacobi stencil, `tsteps` time steps:
#     repeat tsteps times:
#         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
#         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
#
# Elements 0 and n-1 of both A and B are never written (fixed boundaries).
# A and B do not overlap.
#
# GNU assembler, AT&T syntax, System V AMD64:
#     %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
# Uses AVX (256-bit). No AVX-512, no calls, no stack frame.
#
# Floating-point evaluation order matches the C expression exactly
# (left[i]+mid[i] first, then +right[i], then /3.0) so results are
# bit-identical to the scalar reference.
# ---------------------------------------------------------------------------

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

# --- One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, i in [1, n-2] ---
# Arguments: src, dst (full 64-bit registers; must not be %rsi/%rdi/%rdi).
# Clobbers: %r8, %r9, %r10, %rax, %ymm0-%ymm2 (%ymm15 holds the constant 3.0).
        .macro  STENCIL src, dst
        lea     8(\src), %r8            # src cursor: &src[1] (first interior)
        lea     8(\dst), %r9            # dst cursor: &dst[1]
        mov     \src, %r10
        lea     -16(%r10,%rsi,8), %r10  # %r10 = src + 8*n - 16 = &src[n-2]
        lea     -24(%r10), %rax         # &src[n-5]: last valid 4-wide start
                                        # (a block starting here covers exactly
                                        #  src[i-1 .. i+4] <= &src[n-1])

        .p2align 4
.Lvec\@:
        cmp     %rax, %r8
        ja      .Ltail\@
        vmovupd -8(%r8), %ymm0          # src[i-1 .. i+2]
        vmovupd 0(%r8),  %ymm1          # src[i   .. i+3]
        vmovupd 8(%r8),  %ymm2          # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # src[i-1] + src[i]
        vaddpd  %ymm2, %ymm0, %ymm0     # + src[i+1]
        vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
        vmovupd %ymm0, (%r9)            # dst[i .. i+3]
        add     $32, %r8
        add     $32, %r9
        jmp     .Lvec\@

.Ltail\@:                               # 0..3 leftover interior elements
        cmp     %r10, %r8
        ja      .Lsweep_end\@
        vmovsd  -8(%r8), %xmm0          # src[i-1]
        vmovsd  0(%r8),  %xmm1          # src[i]
        vmovsd  8(%r8),  %xmm2          # src[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        add     $8, %r8
        add     $8, %r9
        jmp     .Ltail\@
.Lsweep_end\@:
        .endm

        .p2align 4
jacobi1d:
        endbr64
        vbroadcastsd .Lthird(%rip), %ymm15   # ymm15 = {3.0, 3.0, 3.0, 3.0}

        test    %rdi, %rdi              # (defensive) tsteps <= 0 -> nothing
        jle     .Ldone

        .p2align 4
.Ltimestep:
        STENCIL %rdx, %rcx              # sweep 1: B[1..n-2] <- smooth(A)
        STENCIL %rcx, %rdx              # sweep 2: A[1..n-2] <- smooth(B)
        dec     %rdi
        jne     .Ltimestep

.Ldone:
        vzeroupper                      # clean AVX state before returning
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthird:
        .double 3.0

        .section .note.GNU-stack,"",@progbits

# jacobi1d.S -- 1-D Jacobi stencil kernel.
#
# GNU as, AT&T syntax, x86-64 Linux, System V ABI.
#
# C semantics:
#
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#   {
#       for (long t = 0; t < tsteps; t++) {
#           for (long i = 1; i <= n-2; i++)
#               B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#           for (long i = 1; i <= n-2; i++)
#               A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#       }
#   }
#
# Elements 0 and n-1 of both A and B are never written (fixed boundaries).
# The second update reads the freshly written B values, as per the
# sequential description.
#
# All floating-point work is IEEE-754 double, round-to-nearest, evaluated
# in exactly the order of the C expression:
#     ((A[i-1] + A[i]) + A[i+1]) / 3.0
# A true IEEE divide (vdivpd/vdivsd) is used for the average -- NOT a
# reciprocal multiply -- so results are bit-identical to a straightforward
# C reference such as  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
# Only SSE2/AVX-class (VEX) instructions are used.  No AVX-512.
#
# Entry state:
#   %rdi = tsteps (>= 1),  %rsi = n (>= 3),  %rdx = A,  %rcx = B
#   A and B do not overlap.

        .section .rodata
        .p2align 3
.LC3:                           # divisor 3.0 (exact in binary FP)
        .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function

# ---------------------------------------------------------------------------
# UPD src, dst
#
#   for j = 0 .. n-3  (interior index i = j+1):
#       dst[j+1] = (src[j] + src[j+1] + src[j+2]) / 3.0
#
# in :  %rsi = n (read-only); \src and \dst pointers (unchanged);
#       %ymm4 / %xmm5 hold 3.0 in every lane / in the low lane.
# out : clobbers %rax, %r8, %r9, %r10, %xmm0, %ymm0-%ymm2.
# ---------------------------------------------------------------------------
.macro  UPD src, dst
        lea     -2(%rsi), %r8           # %r8 = m = n - 2 (interior count)
        mov     %r8, %r9
        shl     $3, %r9                 # %r9  = 8*m       : scalar-part end
        mov     %r8, %r10
        and     $-4, %r10
        shl     $3, %r10                # %r10 = 8*(m & ~3): vector-part end
        xor     %eax, %eax              # %rax = 8*j, j = 0
        cmp     %r10, %rax
        jae     .Lsca\@
        .p2align 4
.Lvec\@:
        vmovupd (\src,%rax), %ymm0      # src[j .. j+3]   = (i-1 .. i+2)
        vmovupd 8(\src,%rax), %ymm1     # src[j+1 .. j+4] = (i   .. i+3)
        vmovupd 16(\src,%rax), %ymm2    # src[j+2 .. j+5] = (i+1 .. i+4)
        vaddpd  %ymm1, %ymm0, %ymm0     # (src[i-1] + src[i])
        vaddpd  %ymm2, %ymm0, %ymm0     # (src[i-1] + src[i]) + src[i+1]
        vdivpd  %ymm4, %ymm0, %ymm0     # / 3.0  (correctly rounded average)
        vmovupd %ymm0, 8(\dst,%rax)     # dst[i .. i+3]  (= dst[j+1 .. j+4])
        add     $32, %rax               # advance 4 doubles
        cmp     %r10, %rax
        jb      .Lvec\@
.Lsca\@:
        cmp     %r9, %rax
        jae     .Lfin\@
        vmovsd  (\src,%rax), %xmm0      # src[i-1]
        vaddsd  8(\src,%rax), %xmm0, %xmm0    # + src[i]
        vaddsd  16(\src,%rax), %xmm0, %xmm0   # + src[i+1]
        vdivsd  %xmm5, %xmm0, %xmm0     # / 3.0
        vmovsd  %xmm0, 8(\dst,%rax)     # dst[i]
        add     $8, %rax
        cmp     %r9, %rax
        jb      .Lsca\@
.Lfin\@:
.endm

jacobi1d:
        vbroadcastsd .LC3(%rip), %ymm4    # ymm4 = 3.0 in every lane
        vmovsd  .LC3(%rip), %xmm5         # xmm5 = 3.0 for the scalar tail

.Ltimestep:
        UPD     %rdx, %rcx              # B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0
        UPD     %rcx, %rdx              # A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0
        decq    %rdi
        jne     .Ltimestep

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits

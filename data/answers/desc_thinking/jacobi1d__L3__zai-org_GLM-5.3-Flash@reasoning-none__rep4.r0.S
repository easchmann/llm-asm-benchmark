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
#               B[i] = 0.33333 * (A[i-1] + A[i] + A[i+1]);
#           for (long i = 1; i <= n-2; i++)
#               A[i] = 0.33333 * (B[i-1] + B[i] + B[i+1]);
#       }
#   }
#
# Elements 0 and n-1 of both A and B are never written (fixed boundaries).
# The second update reads the freshly written B values, as per the
# sequential description.
#
# All floating-point work is IEEE-754 double, round-to-nearest, evaluated
# in exactly the order of the C expression:
#     (A[i-1] + A[i]) + A[i+1], then * 0.33333
# No FMA is used, so a straightforward C build produces bit-identical
# results.  Only SSE2/AVX/AVX2-class (VEX) instructions are used.
#
# Entry state:
#   %rdi = tsteps (>= 1),  %rsi = n (>= 3),  %rdx = A,  %rcx = B
#   A and B do not overlap.

        .section .rodata
        .p2align 3
.LC33333:                       # the constant 0.33333 as a double
        .double 0.33333

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function

# ---------------------------------------------------------------------------
# UPD  src, dst
#
#   for j = 0 .. n-3  (interior index i = j+1):
#       dst[j+1] = 0.33333 * (src[j] + src[j+1] + src[j+2])
#
# in :  %rsi = n (read-only); \src and \dst pointers (unchanged);
#       %ymm4 / %xmm5 hold 0.33333 in every lane / the low lane.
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
        vmovupd (\src,%rax), %ymm0      # src[j .. j+3]   = A[i-1 .. i+2]
        vmovupd 8(\src,%rax), %ymm1     # src[j+1 .. j+4] = A[i   .. i+3]
        vmovupd 16(\src,%rax), %ymm2    # src[j+2 .. j+5] = A[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # (A[i-1+k] + A[i+k])
        vaddpd  %ymm2, %ymm0, %ymm0     # (A[i-1+k] + A[i+k]) + A[i+1+k]
        vmulpd  %ymm4, %ymm0, %ymm0     # * 0.33333
        vmovupd %ymm0, 8(\dst,%rax)     # dst[i .. i+3]
        add     $32, %rax               # advance 4 doubles
        cmp     %r10, %rax
        jb      .Lvec\@
.Lsca\@:
        cmp     %r9, %rax
        jae     .Lfin\@
        vmovsd  (\src,%rax), %xmm0      # src[j]   = A[i-1]
        vaddsd  8(\src,%rax), %xmm0, %xmm0    # + A[i]
        vaddsd  16(\src,%rax), %xmm0, %xmm0   # + A[i+1]
        vmulsd  %xmm5, %xmm0, %xmm0     # * 0.33333
        vmovsd  %xmm0, 8(\dst,%rax)     # dst[i]
        add     $8, %rax
        cmp     %r9, %rax
        jb      .Lsca\@
.Lfin\@:
.endm

jacobi1d:
        vbroadcastsd .LC33333(%rip), %ymm4    # ymm4 = 0.33333, every lane
        vmovsd  .LC33333(%rip), %xmm5         # xmm5 = 0.33333 for the tail

.Ltimestep:
        UPD     %rdx, %rcx              # B[1..n-2] = 0.33333 * (A[i-1]+A[i]+A[i+1])
        UPD     %rcx, %rdx              # A[1..n-2] = 0.33333 * (B[i-1]+B[i]+B[i+1])
        decq    %rdi
        jne     .Ltimestep

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits

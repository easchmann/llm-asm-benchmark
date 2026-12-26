# jacobi1d(tsteps, n, A, B)
# x86-64, System V ABI, GNU assembler (AT&T syntax)
#
#   for (t = 0; t < tsteps; t++) {
#       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#   }
#
# The boundary elements A[0], A[n-1], B[0], B[n-1] are never touched.
#
# Register conventions inside the function (no calls are made):
#   rdi = tsteps   rsi = n   rdx = A   rcx = B

        .text

# ---------------------------------------------------------------- macro -----
# SWEEP src, dst   :  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0,
#                     for i = 1 .. n-2
#
# Inner chunks of 4 doubles (ymm) are processed first; the remaining
# 0..3 elements are done with scalar SSE code.  For a chunk starting at
# index i the highest element read is i+4, and i+4 <= n-1 always holds,
# so all accesses stay inside the array.
        .macro  SWEEP src, dst

        movq    %rsi, %r11              # r11 = n-2  (last interior index)
        movq    %rsi, %r8
        subq    $2, %r8                 # r8  = n-2
        andq    $-4, %r8                # r8  = #elements in full ymm chunks
        testq   %r8, %r8
        jz      .Ltail\@

        leaq    8(\src), %r9            # r9  = &src[1]
        leaq    8(\dst), %r10           # r10 = &dst[1]
        movq    %r8, %rax               # chunk counter (multiple of 4)
        .p2align 4
.Lvloop\@:
        vmovupd -8(%r9), %ymm1          # src[i-1 .. i+2]
        vmovupd  0(%r9), %ymm2          # src[i   .. i+3]
        vmovupd  8(%r9), %ymm3          # src[i+1 .. i+4]
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1     # / 3.0
        vmovupd %ymm1, (%r10)           # dst[i .. i+3]
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %rax
        jg      .Lvloop\@

.Ltail\@:
        leaq    1(%r8), %r9             # first scalar index
.Lsloop\@:
        cmpq    %r11, %r9
        jg      .Ldone\@
        vmovsd  -8(\src, %r9, 8), %xmm1 # src[i-1]
        vaddsd ( \src, %r9, 8), %xmm1, %xmm1
        vaddsd   8(\src, %r9, 8), %xmm1, %xmm1
        vdivsd  %xmm2, %xmm1, %xmm1     # / 3.0
        vmovsd  %xmm1, (\dst, %r9, 8)
        incq    %r9
        jmp     .Lsloop\@

.Ldone\@:
        .endm
# -----------------------------------------------------------------------------

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        testq   %rdi, %rdi              # nothing to do for tsteps <= 0
        jle     .Lexit
        cmpq    $3, %rsi                # need at least one interior element
        jl      .Lexit

        vbroadcastsd .LC0(%rip), %ymm0  # 3.0 (packed)
        vmovsd  .LC0(%rip), %xmm2       # 3.0 (scalar)

        .p2align 4
.Louter:
        SWEEP   %rdx, %rcx              # B[i] from A
        SWEEP   %rcx, %rdx              # A[i] from B
        decq    %rdi
        jg      .Louter

.Lexit:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits

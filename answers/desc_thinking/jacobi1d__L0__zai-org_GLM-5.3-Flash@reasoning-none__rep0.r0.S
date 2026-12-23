# =============================================================================
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#   for (long t = 0; t < tsteps; t++) {
#       for (long i = 1; i <= n-2; i++)
#           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#       for (long i = 1; i <= n-2; i++)
#           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#   }
#
# System V AMD64 (Linux): rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register map:
#   r12 = A, r13 = B, r14 = n, r15 = tsteps   (callee-saved)
#   rbx = inner index i                       (callee-saved)
#   r10 = n-5 : last i for which a full 4-lane vector block still fits
#               (block i writes i..i+3, so i+3 <= n-2  =>  i <= n-5)
#   r11 = n-2 : last inner index (bound for the scalar cleanup loop)
#   ymm3 / xmm3 = constant 3.0
#
# Elements 0 and n-1 are never written: every vector store covers exactly
# indices i..i+3 with i >= 1 and i+3 <= n-2, and the scalar cleanup loop
# stops at i = n-2.  All vector loads also stay inside [A,B][0 .. n-1].
# =============================================================================

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 5
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                  # r15 = tsteps
        movq    %rsi, %r14                  # r14 = n
        movq    %rdx, %r12                  # r12 = A
        movq    %rcx, %r13                  # r13 = B

        leaq    -2(%r14), %r11              # r11 = n-2
        leaq    -5(%r14), %r10              # r10 = n-5

        vmovupd .Lc3(%rip), %ymm3           # ymm3 = {3.0,3.0,3.0,3.0}

.Ltime:
        movq    $1, %rbx                    # i = 1

        # ---------------- phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3.0 -----
        cmpq    %r10, %rbx                  # any full 4-lane block? (i <= n-5)
        jg      .Lp1_scalar
        .p2align 4
.Lp1_vec:
        vmovupd -8(%r12,%rbx,8), %ymm0      # A[i-1 .. i+2]
        vaddpd  (%r12,%rbx,8), %ymm0, %ymm0     # += A[i .. i+3]
        vaddpd  8(%r12,%rbx,8), %ymm0, %ymm0    # += A[i+1 .. i+4]
        vdivpd  %ymm3, %ymm0, %ymm0         # / 3.0
        vmovupd %ymm0, (%r13,%rbx,8)        # B[i .. i+3]
        addq    $4, %rbx
        cmpq    %r10, %rbx
        jle     .Lp1_vec

.Lp1_scalar:
        cmpq    %r11, %rbx                  # i <= n-2 ?
        jg      .Lp2_start
        .p2align 4
.Lp1_sloop:
        vmovsd  -8(%r12,%rbx,8), %xmm0      # A[i-1]
        vaddsd  (%r12,%rbx,8), %xmm0, %xmm0     # += A[i]
        vaddsd  8(%r12,%rbx,8), %xmm0, %xmm0    # += A[i+1]
        vdivsd  %xmm3, %xmm0, %xmm0         # / 3.0
        vmovsd  %xmm0, (%r13,%rbx,8)        # B[i]
        incq    %rbx
        cmpq    %r11, %rbx
        jle     .Lp1_sloop

        # ---------------- phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3.0 -----
.Lp2_start:
        movq    $1, %rbx                    # i = 1
        cmpq    %r10, %rbx
        jg      .Lp2_scalar
        .p2align 4
.Lp2_vec:
        vmovupd -8(%r13,%rbx,8), %ymm0      # B[i-1 .. i+2]
        vaddpd  (%r13,%rbx,8), %ymm0, %ymm0
        vaddpd  8(%r13,%rbx,8), %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rbx,8)        # A[i .. i+3]
        addq    $4, %rbx
        cmpq    %r10, %rbx
        jle     .Lp2_vec

.Lp2_scalar:
        cmpq    %r11, %rbx                  # i <= n-2 ?
        jg      .Ltime_end
        .p2align 4
.Lp2_sloop:
        vmovsd  -8(%r13,%rbx,8), %xmm0      # B[i-1]
        vaddsd  (%r13,%rbx,8), %xmm0, %xmm0
        vaddsd  8(%r13,%rbx,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rbx,8)        # A[i]
        incq    %rbx
        cmpq    %r11, %rbx
        jle     .Lp2_sloop

.Ltime_end:
        decq    %r15
        jne     .Ltime

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
.Lfn_end:
        .size   jacobi1d, .Lfn_end-jacobi1d

        # 4 x double 3.0
        .section .rodata
        .p2align 5
.Lc3:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

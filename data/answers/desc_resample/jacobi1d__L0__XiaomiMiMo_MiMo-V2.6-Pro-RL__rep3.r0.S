        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * System V ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * The two sweeps of a time step are identical up to swapping the source and
 * destination array, so one code body is executed twice per time step.
 *
 * The vector loop processes 4 elements per ymm register.  Three neighbouring
 * vectors of the source are summed lane-wise as ((left + centre) + right),
 * which is exactly the scalar evaluation order, and the division is done with
 * vdivpd/vdivsd (not a reciprocal multiply), so the results are bit-identical
 * to the scalar reference.
 *
 * Layout of the fixed loop bounds:
 *   %r8  = # of 4-wide iterations        ((n-2) & ~3) / 4
 *   %r9  = # of leftover scalar elements ((n-2) & 3)   -> 0..3
 *   %r11 = # of elements covered by the vector part     ((n-2) & ~3)
 */

        .p2align 4
jacobi1d:
        vzeroupper

        testq   %rdi, %rdi              # tsteps <= 0 -> nothing to do
        jle     .Lexit
        cmpq    $3, %rsi                # n < 3 -> empty interior
        jl      .Lexit

        # ---- derive the loop bounds (kept for the whole run) ----
        leaq    -2(%rsi), %rax          # number of interior points = n-2
        movq    %rax, %r11
        andq    $-4, %r11               # points processed by the vector loop
        subq    %r11, %rax              # remaining points (0..3)
        movq    %rax, %r9
        movq    %r11, %r8
        shrq    $2, %r8                 # number of 4-wide iterations

        vbroadcastsd .LC3(%rip), %ymm7  # 3.0 in every lane (xmm7 = 3.0 too)

        .p2align 4
.Ltloop:
        movq    %rdx, %r12              # sweep 1: source = A ...
        movq    %rcx, %r13              #                 ... destination = B
        movl    $2, %r15d               # two sweeps per time step

        .p2align 4
.Lsweep:
        xorl    %eax, %eax              # byte offset into the arrays
        movq    %r8, %r10               # vector loop counter
        testq   %r10, %r10
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd  (%r12,%rax),   %ymm0   # src[i-1 .. i+2]
        vmovupd  8(%r12,%rax),  %ymm1   # src[i   .. i+3]
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  16(%r12,%rax), %ymm2   # src[i+1 .. i+4]
        vaddpd   %ymm2, %ymm0, %ymm0    # ((l + c) + r)
        vdivpd   %ymm7, %ymm0, %ymm0    # / 3.0
        vmovupd  %ymm0, 8(%r13,%rax)    # dst[i .. i+3]
        addq     $32, %rax
        decq     %r10
        jnz      .Lvec

.Ltail:
        leaq    (,%r11,8), %rax         # offset of first left-over element
        movq    %r9, %r10               # scalar loop counter (0..3)
        testq   %r10, %r10
        jz      .Lnext

        .p2align 4
.Lsca:
        vmovsd   (%r12,%rax),   %xmm0   # src[i-1]
        vmovsd   8(%r12,%rax),  %xmm1   # src[i]
        vaddsd   %xmm1, %xmm0, %xmm0
        vmovsd   16(%r12,%rax), %xmm2   # src[i+1]
        vaddsd   %xmm2, %xmm0, %xmm0
        vdivsd   %xmm7, %xmm0, %xmm0    # / 3.0
        vmovsd   %xmm0, 8(%r13,%rax)    # dst[i]
        addq     $8, %rax
        decq     %r10
        jnz      .Lsca

.Lnext:
        movq    %r12, %rax              # swap source <-> destination
        movq    %r13, %r12
        movq    %rax, %r13
        decl    %r15d                   # second sweep (A from B)
        jnz     .Lsweep

        decq    %rdi                    # next time step
        jnz     .Ltloop

.Lexit:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.LC3:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * for (long t = 0; t < tsteps; t++) {
 *     for (long i = 1; i < n - 1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (long i = 1; i < n - 1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Implementation notes
 * --------------------
 *  * Only the n-2 elements with indices 1 .. n-2 are stored; A[0], A[n-1],
 *    B[0], B[n-1] are never written.
 *  * The elements to be written are split into complete groups of 4 and a
 *    remainder of 0..3 elements.  A group of 4 is evaluated with AVX2
 *    (unrolled vector loop), the remainder with SSE2 scalar instructions.
 *  * Block j (j = 0,1,2,...) sits at output index i = 4j+1 and reads
 *    A[4j .. 4j+5]; because 4j <= n-6 for every processed block, the read
 *    range is always inside 0 .. n-1 (and the same for the B sweep).
 *  * The floating point operations are identical to the C ones: the sum is
 *    formed left to right as (A[i-1] + A[i]) + A[i+1] and divided by the
 *    exact constant 3.0 (no reciprocal multiplication, no FMA fusion), so
 *    the results are bit-identical to the reference code.
 *  * A runtime CPUID/XGETBV check gates the AVX2 path; if the CPU or the OS
 *    does not support 256-bit FP state, no AVX instruction is ever executed
 *    and the purely SSE2 scalar loops run.  Hence the code works on any
 *    x86-64 machine.
 */

        .section .rodata
        .align 32
.LC0:   .double 3.0, 3.0, 3.0, 3.0
        .align 8
.LC1:   .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        cmpq    $3, %rsi                 # nothing to do if n < 3
        jl      .Lret
        testq   %rdi, %rdi               # nothing to do if tsteps <= 0
        jle     .Lret

        pushq   %rbx                     # lives across CPUID
        pushq   %r12                     # vector-block mask

        # ---------------------------------------------------------------
        # Detect AVX2 (256-bit FP) plus OS support for YMM state.
        # ---------------------------------------------------------------
        movq    %rdx, %r8                # CPUID clobbers rdx and rcx
        movq    %rcx, %r9
        xorl    %r12d, %r12d             # default: no AVX2 -> scalar only
        xorl    %eax, %eax
        cpuid                            # max. basic leaf in eax
        cmpl    $7, %eax
        jb      .Lcpu_done
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax        # OSXSAVE (27) and AVX (28)
        cmpl    $0x18000000, %eax
        jne     .Lcpu_done
        xorl    %ecx, %ecx
        .byte   0x0f, 0x01, 0xd0         # xgetbv -> edx:eax = XCR0
        andl    $6, %eax                 # XMM (bit 1) and YMM (bit 2) state
        cmpl    $6, %eax
        jne     .Lcpu_done
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $32, %ebx                # AVX2 = leaf 7, EBX bit 5
        jz      .Lcpu_done
        movq    $-1, %r12                # mask: keep all block counts
.Lcpu_done:
        movq    %r8, %rdx
        movq    %r9, %rcx

        testq   %r12, %r12
        jz      .Lconst_done
        vmovupd .LC0(%rip), %ymm15       # 3.0 3.0 3.0 3.0
.Lconst_done:

        # ---------------------------------------------------------------
        # outer time loop
        # ---------------------------------------------------------------
.Lstep:
        # ======== B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ================
        leaq    -2(%rsi), %r10           # n-2 elements to store
        shrq    $2, %r10                 # complete groups of 4
        andq    %r12, %r10               # 0 if AVX2 is not available
        movq    %rdx, %r8                # &A[i-1]  (i starts at 1)
        leaq    8(%rcx), %r9             # &B[i]
        testq   %r10, %r10
        jz      .Lb1_scalar

        .p2align 5
.Lb1_vec:
        vmovupd (%r8), %ymm0             # A[i-1 .. i+2]
        vmovupd 8(%r8), %ymm1            # A[i   .. i+3]
        vmovupd 16(%r8), %ymm2           # A[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0      # (A[i-1]+A[i]) + ...
        vaddpd  %ymm2, %ymm0, %ymm0      # ... + A[i+1]
        vdivpd  %ymm15, %ymm0, %ymm0     # / 3.0
        vmovupd %ymm0, (%r9)             # B[i .. i+3]
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     .Lb1_vec

.Lb1_scalar:
        leaq    -8(%rcx,%rsi,8), %r11    # &B[n-1]: first address not stored
.Lb1_s:
        cmpq    %r11, %r9
        jae     .Lb1_done
        movsd   (%r8), %xmm0             # A[i-1]
        addsd   8(%r8), %xmm0            # + A[i]
        addsd   16(%r8), %xmm0           # + A[i+1]
        divsd   .LC1(%rip), %xmm0        # / 3.0
        movsd   %xmm0, (%r9)             # B[i]
        addq    $8, %r8
        addq    $8, %r9
        jmp     .Lb1_s
.Lb1_done:

        # ======== A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ================
        leaq    -2(%rsi), %r10
        shrq    $2, %r10
        andq    %r12, %r10
        movq    %rcx, %r8                # &B[i-1]
        leaq    8(%rdx), %r9             # &A[i]
        testq   %r10, %r10
        jz      .Lb2_scalar

        .p2align 5
.Lb2_vec:
        vmovupd (%r8), %ymm0             # B[i-1 .. i+2]
        vmovupd 8(%r8), %ymm1            # B[i   .. i+3]
        vmovupd 16(%r8), %ymm2           # B[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0     # / 3.0
        vmovupd %ymm0, (%r9)             # A[i .. i+3]
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     .Lb2_vec

.Lb2_scalar:
        leaq    -8(%rdx,%rsi,8), %r11    # &A[n-1]: first address not stored
.Lb2_s:
        cmpq    %r11, %r9
        jae     .Lb2_done
        movsd   (%r8), %xmm0             # B[i-1]
        addsd   8(%r8), %xmm0            # + B[i]
        addsd   16(%r8), %xmm0           # + B[i+1]
        divsd   .LC1(%rip), %xmm0        # / 3.0
        movsd   %xmm0, (%r9)             # A[i]
        addq    $8, %r8
        addq    $8, %r9
        jmp     .Lb2_s
.Lb2_done:

        decq    %rdi                     # next time step
        jnz     .Lstep

        testq   %r12, %r12
        jz      .Lfinish
        vzeroupper
.Lfinish:
        popq    %r12
        popq    %rbx
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits

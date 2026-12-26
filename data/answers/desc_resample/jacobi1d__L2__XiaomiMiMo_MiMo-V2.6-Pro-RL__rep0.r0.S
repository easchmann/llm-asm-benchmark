/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
 *
 * for (t = 0; t < tsteps; ++t) {
 *     for (i = 1; i <= n-2; ++i) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i <= n-2; ++i) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Elements 0 and n-1 of both arrays are never read-as-output and never written.
 * The two arrays do not overlap, so each phase sees a consistent source array.
 *
 * Inner loops are vectorised with 4 doubles per AVX2 register (256-bit).
 * A block starting at i covers outputs i..i+3 and needs source elements
 * i-1 .. i+4, so a full block is only started while i <= n-5 (this keeps all
 * loads and stores inside [0, n-1] and inside the interior range).  The
 * remaining <= 3 interior points are done with scalar code.  If AVX2 (with
 * OS support for the YMM state) is unavailable, a plain SSE2 scalar path is
 * used instead, so the routine runs on any x86-64 CPU.
 */

        .text

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* arguments into callee-saved regs (cpuid destroys rax/rbx/rcx/rdx) */
        movq    %rdx, %r12              /* A      */
        movq    %rcx, %r13              /* B      */
        movq    %rsi, %r14              /* n      */
        movq    %rdi, %r15              /* tsteps */

        leaq    -2(%r14), %r9           /* r9 = n-2 : last interior index      */
        leaq    -5(%r14), %r8           /* r8 = n-5 : last start of a full
                                           4-wide block (reads src[i-1..i+4]) */

        /* ---------- feature detection: AVX2 + OS YMM state ---------- */
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       /* CPUID.1:ECX bit27 OSXSAVE, bit28 AVX */
        cmpl    $0x18000000, %ecx
        jne     .Lscalar
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XCR0.XMM | XCR0.YMM */
        cmpl    $6, %eax
        jne     .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $32, %ebx               /* CPUID.7.0:EBX.AVX2 (bit 5) */
        jz      .Lscalar

        /* ======================= AVX2 path ======================= */
        vbroadcastsd .LC3(%rip), %ymm15 /* {|3.0|3.0|3.0|3.0|} */

        .p2align 4
.Lstep:
        /* ---- phase 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---- */
        movq    $1, %r11                /* i = 1 */
        cmpq    $1, %r8                 /* any full 4-wide block? */
        jl      .Lp1_tail
        .p2align 4
.Lp1_vec:
        leaq    (%r12,%r11,8), %rdi     /* &A[i] */
        vmovupd -8(%rdi), %ymm0         /* A[i-1 .. i+2] */
        vmovupd (%rdi), %ymm1           /* A[i   .. i+3] */
        vmovupd 8(%rdi), %ymm2          /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (a+b)+c : same order as C code */
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0 (exact division, not 1/3) */
        leaq    (%r13,%r11,8), %rdi     /* &B[i] */
        vmovupd %ymm0, (%rdi)           /* B[i .. i+3] */
        addq    $4, %r11
        cmpq    %r11, %r8
        jge     .Lp1_vec
.Lp1_tail:
        cmpq    %r11, %r9
        jl      .Lp2_head
        .p2align 4
.Lp1_sloop:
        leaq    (%r12,%r11,8), %rdi
        vmovsd  -8(%rdi), %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vaddsd  8(%rdi), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        leaq    (%r13,%r11,8), %rdi
        vmovsd  %xmm0, (%rdi)
        addq    $1, %r11
        cmpq    %r11, %r9
        jge     .Lp1_sloop

.Lp2_head:
        /* ---- phase 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---- */
        movq    $1, %r11                /* i = 1 */
        cmpq    $1, %r8
        jl      .Lp2_tail
        .p2align 4
.Lp2_vec:
        leaq    (%r13,%r11,8), %rdi     /* &B[i] (updated in phase 1) */
        vmovupd -8(%rdi), %ymm0
        vmovupd (%rdi), %ymm1
        vmovupd 8(%rdi), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        leaq    (%r12,%r11,8), %rdi     /* &A[i] */
        vmovupd %ymm0, (%rdi)
        addq    $4, %r11
        cmpq    %r11, %r8
        jge     .Lp2_vec
.Lp2_tail:
        cmpq    %r11, %r9
        jl      .Lstep_next
        .p2align 4
.Lp2_sloop:
        leaq    (%r13,%r11,8), %rdi
        vmovsd  -8(%rdi), %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vaddsd  8(%rdi), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        leaq    (%r12,%r11,8), %rdi
        vmovsd  %xmm0, (%rdi)
        addq    $1, %r11
        cmpq    %r11, %r9
        jge     .Lp2_sloop

.Lstep_next:
        subq    $1, %r15
        jnz     .Lstep

        vzeroupper
        jmp     .Lret

        /* ============ fallback: baseline SSE2 (no AVX used) ============ */
        .p2align 4
.Lscalar:
.Ls_step:
        movq    $1, %r11                /* i = 1 */
.Ls_p1:
        cmpq    %r11, %r9               /* i <= n-2 ? */
        jl      .Ls_p2
        leaq    (%r12,%r11,8), %rdi
        movsd   -8(%rdi), %xmm0
        addsd   (%rdi), %xmm0
        addsd   8(%rdi), %xmm0
        divsd   .LC3(%rip), %xmm0
        leaq    (%r13,%r11,8), %rdi
        movsd   %xmm0, (%rdi)
        addq    $1, %r11
        jmp     .Ls_p1
.Ls_p2:
        movq    $1, %r11
.Ls_p2_loop:
        cmpq    %r11, %r9
        jl      .Ls_next
        leaq    (%r13,%r11,8), %rdi
        movsd   -8(%rdi), %xmm0
        addsd   (%rdi), %xmm0
        addsd   8(%rdi), %xmm0
        divsd   .LC3(%rip), %xmm0
        leaq    (%r12,%r11,8), %rdi
        movsd   %xmm0, (%rdi)
        addq    $1, %r11
        jmp     .Ls_p2_loop
.Ls_next:
        subq    $1, %r15
        jnz     .Ls_step
        /* fall through */

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC3:
        .double 3.0

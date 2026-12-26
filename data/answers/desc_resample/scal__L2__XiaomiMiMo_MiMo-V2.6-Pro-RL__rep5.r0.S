/*
 *  void scal(long n, double a, double *x)
 *
 *  System V AMD64:  rdi = n, xmm0 = a, rdx = x
 *  Computes  x[i] = a * x[i]  for i = 0 .. n-1  (in place).
 *
 *  Vectorised:
 *    - AVX2 (4 doubles/lane, unrolled 2x) when the CPU and the OS
 *      support it (detected once with CPUID/XGETBV, result cached).
 *    - SSE2 (2 doubles) as the always-available fallback path.
 *  Element-wise multiply only (no FMA, no accumulation), so the results
 *  are bit-identical to the plain scalar definition.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        .cfi_startproc

        movq    %rdx, %r8                   /* r8 = x (cpuid destroys rdx) */

        movl    feature_flag(%rip), %r10d   /* 0 = unknown, 1 = SSE2 only,
                                               2 = AVX2 available           */
        testl   %r10d, %r10d
        jnz     .Ldispatch

        /* ---- first call: detect AVX2 (CPU + OS support) ---- */
        movl    $1, %eax
        cpuid                               /* clobbers eax,ebx,ecx,edx     */
        movl    %ecx, %eax
        andl    $0x18000000, %eax           /* OSXSAVE(27) | AVX(28)        */
        cmpl    $0x18000000, %eax
        jne     .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                              /* EAX = XCR0[31:0]             */
        andl    $0x00000006, %eax           /* XMM(1) | YMM(2) state        */
        cmpl    $0x00000006, %eax
        jne     .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx                 /* AVX2 = EBX bit 5             */
        jz      .Lno_avx2
        movl    $2, %r10d
        movl    %r10d, feature_flag(%rip)
        jmp     .Ldispatch
.Lno_avx2:
        movl    $1, %r10d
        movl    %r10d, feature_flag(%rip)

.Ldispatch:
        cmpl    $2, %r10d
        jl      .Lsse2

        /* ================= AVX2 path ================= */
        vbroadcastsd %xmm0, %ymm0           /* ymm0 = a,a,a,a               */
        cmpq    $8, %rdi
        jl      .Lavx2_lt8

        .p2align 4
.Lavx2_loop8:
        vmovupd (%r8), %ymm1
        vmovupd 32(%r8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%r8)
        vmovupd %ymm2, 32(%r8)
        addq    $64, %r8
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lavx2_loop8

.Lavx2_lt8:
        cmpq    $4, %rdi
        jl      .Lavx2_tail
        vmovupd (%r8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        subq    $4, %rdi

.Lavx2_tail:                                /* 0..3 remaining elements      */
        testq   %rdi, %rdi
        jz      .Ldone_avx2
.Lavx2_scalar:
        vmulsd  (%r8), %xmm0, %xmm1         /* xmm0[0] = a (broadcast)      */
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        decq    %rdi
        jnz     .Lavx2_scalar

.Ldone_avx2:
        vzeroupper
        ret

        /* ================= SSE2 path ================= */
.Lsse2:
        unpcklpd %xmm0, %xmm0               /* xmm0 = a,a                   */
        cmpq    $4, %rdi
        jl      .Lsse2_lt4

        .p2align 4
.Lsse2_loop4:
        movupd  (%r8), %xmm1
        movupd  16(%r8), %xmm2
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        movupd  %xmm1, (%r8)
        movupd  %xmm2, 16(%r8)
        addq    $32, %r8
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lsse2_loop4

.Lsse2_lt4:
        cmpq    $2, %rdi
        jl      .Lsse2_tail
        movupd  (%r8), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  %xmm1, (%r8)
        addq    $16, %r8
        subq    $2, %rdi

.Lsse2_tail:
        testq   %rdi, %rdi
        jz      .Ldone_sse2
.Lsse2_scalar:
        movsd   (%r8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%r8)
        addq    $8, %r8
        decq    %rdi
        jnz     .Lsse2_scalar

.Ldone_sse2:
        ret

        .cfi_endproc
        .size   scal, .-scal

        .bss
        .align  4
        .local  feature_flag
        .type   feature_flag, @object
        .size   feature_flag, 4
feature_flag:
        .zero   4

        .section .note.GNU-stack,"",@progbits

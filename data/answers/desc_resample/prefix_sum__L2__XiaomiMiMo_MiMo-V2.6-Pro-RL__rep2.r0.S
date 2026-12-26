/* ---------------------------------------------------------------------------
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i] ,   0 <= i < n   (64-bit signed, wraps)
 *
 * SysV AMD64 ABI:  rdi = n, rsi = a, rdx = out.
 * GNU assembler, AT&T syntax.  Leaf function: it calls nothing.
 *
 * Fast path (AVX2): processes 8 longs (two 32-byte words) per iteration.
 *   - each 256-bit word gets its own intra-word inclusive prefix sum using
 *     VPSLLDQ + VPADDQ + VPERMQ + VPERM2I128,
 *   - the running sum that chains the words together is kept in a *broadcast*
 *     ymm register (all four 64-bit lanes equal), so it can be added to a
 *     whole word with a single VPADDQ.  The next carry is obtained for free as
 *     the top element of the last written word.
 * Slow path (no AVX2, as reported by CPUID): plain scalar loop.
 * ------------------------------------------------------------------------- */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        .cfi_startproc
        pushq   %rbx                    /* CPUID clobbers RBX (callee-saved) */
        .cfi_def_cfa_offset 16
        .cfi_offset 3, -16

        movq    %rdx, %r8               /* keep 'out' across CPUID */

        /* ---- does the CPU + OS support AVX2 with YMM state? ---- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx       /* CPUID.1:ECX.27  OSXSAVE */
        je      .Lscalar
        testl   $0x10000000, %ecx       /* CPUID.1:ECX.28  AVX */
        je      .Lscalar
        xgetbv
        andl    $6, %eax                /* XCR0.XMM (1) | XCR0.YMM (2) */
        cmpl    $6, %eax
        jne     .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* CPUID.7:EBX.5  AVX2 */
        je      .Lscalar

        movq    %r8, %rdx               /* rdx = out again */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* number of 64-byte blocks (n/8) */
        vpxor   %ymm9, %ymm9, %ymm9     /* ymm9 = [ C C C C ], C = 0 */
        testq   %rcx, %rcx
        je      .Lvgather

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0           /* v0 = [x0 x1 x2 x3] */
        vmovdqu 32(%rsi), %ymm1         /* v1 = [y0 y1 y2 y3] */

        /* ---- inclusive prefix sum inside the 4 lanes of ymm0 ---- */
        vpslldq $8, %ymm0, %ymm2        /* [ 0  x0  0  x2 ] */
        vpaddq  %ymm2, %ymm0, %ymm2     /* [x0, x0+x1, x2, x2+x3] */
        vpermq  $0x55, %ymm2, %ymm6     /* broadcast lane 1 = x0+x1 */
        vperm2i128 $0x08, %ymm6, %ymm6, %ymm6   /* [ 0   0   x0+x1  x0+x1 ] */
        vpaddq  %ymm6, %ymm2, %ymm2     /* P0 = [x0, x0+x1, x0+x1+x2, sum(v0)] */

        /* ---- inclusive prefix sum inside the 4 lanes of ymm1 ---- */
        vpslldq $8, %ymm1, %ymm3
        vpaddq  %ymm3, %ymm1, %ymm3
        vpermq  $0x55, %ymm3, %ymm6
        vperm2i128 $0x08, %ymm6, %ymm6, %ymm6
        vpaddq  %ymm6, %ymm3, %ymm3     /* P1 = [y0, y0+y1, y0+y1+y2, sum(v1)] */

        vpaddq  %ymm9, %ymm2, %ymm2     /* out0 = P0 + C   */
        vpermq  $0xFF, %ymm2, %ymm6     /* W = out0[3] = C + sum(v0), broadcast */
        vpaddq  %ymm6, %ymm3, %ymm3     /* out1 = P1 + W   */
        vpermq  $0xFF, %ymm3, %ymm9     /* C = out1[3] = C + sum(v0) + sum(v1) */

        vmovdqu %ymm2, (%rdx)
        vmovdqu %ymm3, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lvloop

.Lvgather:
        vmovdqu %ymm9, -32(%rsp)        /* scratch: red zone, no calls here */
        movq    -32(%rsp), %r8          /* running sum in a GPR */

        movq    %rdi, %rcx
        andq    $7, %rcx                /* remaining elements: n % 8 */
        je      .Ldone
        .p2align 4
.Ltail:
        addq    (%rsi), %r8
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail
        jmp     .Ldone

        /* ---- no AVX2: scalar version ---- */
        .p2align 4
.Lscalar:
        movq    %r8, %rdx               /* restore 'out' */
        xorq    %r8, %r8                /* running sum */
        movq    %rdi, %rcx
.Lsloop:
        addq    (%rsi), %r8
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lsloop

.Ldone:
        popq    %rbx
        ret
        .cfi_endproc
        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits

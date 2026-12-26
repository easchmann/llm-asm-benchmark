/* prefix_sum.S -- inclusive prefix sums of a 64-bit array.
 *
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI:   %rdi = n (n >= 1),   %rsi = a,   %rdx = out
 *
 * Computes, wrapping modulo 2^64 exactly like the C reference loop:
 *     for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * Strategy
 *   * AVX2 (runtime detected once via CPUID/XGETBV, result cached in .bss):
 *       one YMM register holds 4 longs; a block of 4 is scanned with
 *           u = v + vpslldq(v,8)      ->  [a0, a0+a1, a2,     a2+a3]
 *               (vpslldq shifts each 128-bit lane INDEPENDENTLY)
 *           L = vpermq broadcast(u[1])
 *           m = vperm2i128(L, 0x04)   ->  [0, 0, L, L]  (low lane zeroed)
 *           u = u + m                 ->  [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
 *           r = u + carry (uniform over all lanes)
 *           carry' = broadcast(r[3])
 *       Main loop: two blocks per iteration (8 longs), then one optional
 *       4-long block, then a scalar loop for the 0..3 remaining longs.
 *   * no AVX2: SSE2 fallback, 2 longs per iteration (same idiom), scalar tail.
 *   * n < 4: plain scalar loop from a zero carry.
 *
 * No calls, no AVX-512.  Assemble: as --64 prefix_sum.S
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .bss
        .local  prefix_sum_cpuinfo           /* 0 unknown, 1 no-AVX2, 2 AVX2 */
prefix_sum_cpuinfo:
        .zero   4
        .text

        .p2align 5
prefix_sum:
        pushq   %rbx                         /* CPUID clobbers %rbx           */
        movq    %rdx, %r8                    /* move `out` off %rdx           */
        movl    prefix_sum_cpuinfo(%rip), %r9d
        testl   %r9d, %r9d
        jne     .Ldispatch

        /* ---------------- CPUID capability detection ---------------- */
        movl    $1, %eax
        cpuid                                /* leaf 1                        */
        movl    %ecx, %r9d
        andl    $0x18000000, %r9d            /* ECX[28]=AVX, ECX[27]=OSXSAVE  */
        cmpl    $0x18000000, %r9d
        jne     .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                                /* leaf 7                        */
        andl    $0x20, %ebx                  /* EBX[5] = AVX2                 */
        cmpl    $0x20, %ebx
        jne     .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                               /* XCR0: need SSE(bit1)+YMM(bit2)*/
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lno_avx2
        movl    $2, %r9d
        jmp     .Lstore_info
.Lno_avx2:
        movl    $1, %r9d
.Lstore_info:
        movl    %r9d, prefix_sum_cpuinfo(%rip)

        /* ---------------- dispatch ---------------- */
.Ldispatch:
        movq    %rdi, %rcx                   /* CPUID clobbered %rcx          */
        shlq    $3, %rcx                     /* %rcx = bytes left             */
        cmpq    $32, %rcx
        jb      .Lscalar_zero                /* n < 4: plain scalar loop      */
        cmpl    $1, %r9d
        je      .Lsse                        /* no AVX2 -> SSE2 fallback      */

        /* ================= AVX2 fast path ================= */
        vpxor   %xmm3, %xmm3, %xmm3          /* incoming carry broadcast = 0  */
        .p2align 4
.Lv8:                                        /* ---- 8 longs / iteration ---- */
        cmpq    $64, %rcx
        jb      .Lv4
        /* block A */
        vmovdqu (%rsi), %ymm1                /* v = [a0,a1 | a2,a3]           */
        vpslldq $8, %ymm1, %ymm2             /* per lane:      [0,a0] [0,a2]  */
        vpaddq  %ymm1, %ymm2, %ymm2          /* [a0,a0+a1]     [a2,a2+a3]     */
        vpermq  $0x55, %ymm2, %ymm1          /* broadcast qword1 (= a0+a1)    */
        vperm2i128 $0x04, %ymm1, %ymm1, %ymm1 /* [0,0 | L,L]  (low lane zero) */
        vpaddq  %ymm1, %ymm2, %ymm2          /* full prefix inside the block  */
        vpaddq  %ymm3, %ymm2, %ymm2          /* fold in incoming carry        */
        vmovdqu %ymm2, (%r8)
        vpermq  $0xFF, %ymm2, %ymm3          /* carry' = broadcast(qword3)    */
        /* block B */
        vmovdqu 32(%rsi), %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm2
        vpermq  $0x55, %ymm2, %ymm1
        vperm2i128 $0x04, %ymm1, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm2, %ymm2
        vpaddq  %ymm3, %ymm2, %ymm2
        vmovdqu %ymm2, 32(%r8)
        vpermq  $0xFF, %ymm2, %ymm3
        addq    $64, %rsi
        addq    $64, %r8
        subq    $64, %rcx
        jmp     .Lv8

        .p2align 4
.Lv4:                                        /* ---- one 4-long block ----    */
        cmpq    $32, %rcx
        jb      .Ltail
        vmovdqu (%rsi), %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm2
        vpermq  $0x55, %ymm2, %ymm1
        vperm2i128 $0x04, %ymm1, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm2, %ymm2
        vpaddq  %ymm3, %ymm2, %ymm2
        vmovdqu %ymm2, (%r8)
        vpermq  $0xFF, %ymm2, %ymm3
        addq    $32, %rsi
        addq    $32, %r8
        subq    $32, %rcx
                                             /* fall through: 0..3 longs left */
.Ltail:
        vmovq   %xmm3, %rax                  /* carry as a scalar             */
        vzeroupper
                                             /* fall through                  */
.Lscalar:
        testq   %rcx, %rcx
        je      .Ldone
.Lsloop:
        addq    (%rsi), %rax
        movq    %rax, (%r8)
        addq    $8, %rsi
        addq    $8, %r8
        subq    $8, %rcx
        jnz     .Lsloop
.Ldone:
        popq    %rbx
        ret

        /* ================= SSE2 fallback ================= */
.Lsse:
        pxor    %xmm3, %xmm3                 /* carry pair [c, c] = 0         */
        .p2align 4
.Lss2:                                       /* ---- 2 longs / iteration ---- */
        cmpq    $16, %rcx
        jb      .Lssx
        movdqu  (%rsi), %xmm1
        movdqa  %xmm1, %xmm2
        pslldq  $8,  %xmm2                   /* [0, a0]                       */
        paddq   %xmm2, %xmm1                 /* [a0, a0+a1]                   */
        paddq   %xmm3, %xmm1                 /* + incoming carry              */
        movdqu  %xmm1, (%r8)
        pshufd  $0xFA, %xmm1, %xmm3          /* carry' = broadcast(qword1)    */
        addq    $16, %rsi
        addq    $16, %r8
        subq    $16, %rcx
        jmp     .Lss2
.Lssx:
        movq    %xmm3, %rax                  /* 0..1 long left: scalar        */
        jmp     .Lscalar

.Lscalar_zero:
        xorl    %eax, %eax                   /* cold start: carry = 0         */
        jmp     .Lscalar

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits

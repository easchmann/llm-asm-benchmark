/*  void prefix_sum(long n, const long *a, long *out);
 *
 *  System V AMD64 ABI :  %rdi = n, %rsi = a, %rdx = out
 *
 *  Inclusive scan of 64-bit signed integers.
 *
 *  Execution is dispatched once per CPU (result cached in a static byte):
 *
 *    - SSE2 path  : baseline x86-64, 2 longs per iteration.
 *    - AVX2 path  : only entered when CPUID reports AVX2 *and* the OS
 *                   enables the YMM state (XGETBV), 16 longs per iteration
 *                   in the main loop, 4 longs in the tail loop.
 *
 *  No AVX-512/EVEX encoding is used anywhere.  Nothing is called, no
 *  callee-saved register is lost (%rbx is saved/restored because CPUID
 *  clobbers it).
 *
 *  Vector scan for one group of 4 longs, ymm0 = [v0 v1 v2 v3]:
 *
 *      t   = [v0, v0+v1, v2, v2+v3]           (vpslldq + vpaddq)
 *      b   = [t1, t1, t1, t1]                 (vpermq $0x55)
 *      b'  = [0, 0, t1, t1]                   (vperm2i128 $0x08)
 *      p   = t + b' = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
 *
 *  p is the local prefix sum of the group, p[3] is the group total.
 */

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    pushq   %rbx
    movq    %rdx, %r11              /* keep `out` over the CPUID probes  */

    movzbl  .Lavx2_ok(%rip), %eax
    testl   %eax, %eax
    jne     .Lhave_flag

    /* ---- first call: look for AVX2 + OS support for the YMM state ---- */
    xorl    %eax, %eax
    cpuid                           /* EAX = maximum basic leaf          */
    cmpl    $7, %eax
    jb      .Lno_avx2
    movl    $1, %eax
    cpuid                           /* ECX = feature information         */
    testl   $(1 << 27), %ecx        /* OSXSAVE ?                         */
    jz      .Lno_avx2
    testl   $(1 << 28), %ecx        /* AVX   ?                           */
    jz      .Lno_avx2
    xorl    %ecx, %ecx
    xgetbv                          /* EAX = XCR0                        */
    andl    $6, %eax
    cmpl    $6, %eax                /* XMM and YMM state enabled ?       */
    jne     .Lno_avx2
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $(1 << 5), %ebx         /* AVX2 ?                            */
    jz      .Lno_avx2
    movb    $1, .Lavx2_ok(%rip)     /* 1 : AVX2 usable                   */
    movl    $1, %eax
    jmp     .Lhave_flag
.Lno_avx2:
    movb    $2, .Lavx2_ok(%rip)     /* 2 : AVX2 not usable               */
    movl    $2, %eax
.Lhave_flag:
    movq    %r11, %rdx              /* restore `out`                     */
    cmpl    $1, %eax
    je      .Lavx2

    /* ==================================================================
     *  SSE2 path -- valid on every x86-64 processor.
     *  ================================================================== */
.Lsse2:
    movq    %rdi, %rcx
    andq    $1, %rcx                /* k = n % 2                          */
    subq    %rcx, %rdi              /* even number left                   */
    xorl    %eax, %eax
    testq   %rcx, %rcx
    je      .Lsse_carry
    movq    (%rsi), %rax            /* s = a[0]                           */
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
.Lsse_carry:
    movq    %rax, %xmm3
    punpcklqdq %xmm3, %xmm3         /* carry = [s, s]                     */

    testq   %rdi, %rdi
    je      .Lsse_done

    .p2align 4
.Lsse_loop:                         /* handles 2 longs per iteration      */
    movdqu  (%rsi), %xmm0           /* [v0, v1]                            */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               /* [0, v0]                             */
    paddq   %xmm1, %xmm0            /* [v0, v0+v1]                         */
    paddq   %xmm3, %xmm0            /* add running carry                   */
    movdqu  %xmm0, (%rdx)
    pshufd  $0xEE, %xmm0, %xmm3     /* carry = [total, total]              */
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    jne     .Lsse_loop
.Lsse_done:
    /* no AVX state has been touched, so no vzeroupper is needed */
    jmp     .Lepilogue

    /* ==================================================================
     *  AVX2 path.
     *  ================================================================== */
    .p2align 4
.Lavx2:
    movq    %rdi, %rcx
    andq    $3, %rcx                /* k = n % 4                          */
    subq    %rcx, %rdi
    xorl    %eax, %eax
    testq   %rcx, %rcx
    je      .Lav_carry
.Lav_head:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lav_head
.Lav_carry:
    vmovq       %rax, %xmm2         /* replicate the carry over a ymm      */
    vshufpd     $0, %xmm2, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2     /* ymm2 = [c,c,c,c]           */

    testq   %rdi, %rdi
    je      .Lav_done

    cmpq    $16, %rdi
    jb      .Lav_small

    /* ---- main loop: 16 longs (4 ymm groups) per iteration ---------- */
    .p2align 4
.Lav_big:
    /* group 0 ------------------------------------------------------- */
    vmovdqu      (%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0            /* [v0, v0+v1, v2, v2+v3] */
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0            /* local prefix of group 0 */

    /* group 1 ------------------------------------------------------- */
    vmovdqu      32(%rsi), %ymm3
    vpslldq      $8, %ymm3, %ymm4
    vpaddq       %ymm4, %ymm3, %ymm3
    vpermq       $0x55, %ymm3, %ymm4
    vperm2i128   $0x08, %ymm4, %ymm4, %ymm4
    vpaddq       %ymm4, %ymm3, %ymm3

    /* group 2 ------------------------------------------------------- */
    vmovdqu      64(%rsi), %ymm5
    vpslldq      $8, %ymm5, %ymm6
    vpaddq       %ymm6, %ymm5, %ymm5
    vpermq       $0x55, %ymm5, %ymm6
    vperm2i128   $0x08, %ymm6, %ymm6, %ymm6
    vpaddq       %ymm6, %ymm5, %ymm5

    /* group 3 ------------------------------------------------------- */
    vmovdqu      96(%rsi), %ymm7
    vpslldq      $8, %ymm7, %ymm4
    vpaddq       %ymm4, %ymm7, %ymm7
    vpermq       $0x55, %ymm7, %ymm4
    vperm2i128   $0x08, %ymm4, %ymm4, %ymm4
    vpaddq       %ymm4, %ymm7, %ymm7

    /* group totals, replicated -------------------------------------- */
    vpermq       $0xFF, %ymm0, %ymm8
    vpermq       $0xFF, %ymm3, %ymm9
    vpermq       $0xFF, %ymm5, %ymm10
    vpermq       $0xFF, %ymm7, %ymm11

    /* per-group offsets (short carry chain: 4 adds per 16 elements) -- */
    vpaddq       %ymm2, %ymm8, %ymm12      /* o1 = c + t0                */
    vpaddq       %ymm12, %ymm9, %ymm13     /* o2 = c + t0 + t1           */
    vpaddq       %ymm13, %ymm10, %ymm14    /* o3 = c + t0 + t1 + t2      */

    vpaddq       %ymm2, %ymm0, %ymm0
    vpaddq       %ymm12, %ymm3, %ymm3
    vpaddq       %ymm13, %ymm5, %ymm5
    vpaddq       %ymm14, %ymm7, %ymm7

    vmovdqu      %ymm0, (%rdx)
    vmovdqu      %ymm3, 32(%rdx)
    vmovdqu      %ymm5, 64(%rdx)
    vmovdqu      %ymm7, 96(%rdx)

    vpaddq       %ymm14, %ymm11, %ymm2     /* new carry = c + total      */

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lav_big

    /* ---- tail: 0..12 elements, a multiple of 4 -------------------- */
.Lav_small:
    testq   %rdi, %rdi
    je      .Lav_done

    .p2align 4
.Lav_small_loop:
    vmovdqu      (%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpaddq       %ymm2, %ymm0, %ymm0
    vmovdqu      %ymm0, (%rdx)
    vpermq       $0xFF, %ymm0, %ymm2
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jne     .Lav_small_loop

.Lav_done:
    vzeroupper
    jmp     .Lepilogue

.Lepilogue:
    popq    %rbx
    ret

    .size   prefix_sum, .-prefix_sum

    .data
    .p2align 3
.Lavx2_ok:
    .byte   0

    .section    .note.GNU-stack,"",@progbits

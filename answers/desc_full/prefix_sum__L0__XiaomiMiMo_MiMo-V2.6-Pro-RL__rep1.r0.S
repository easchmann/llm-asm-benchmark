/*  prefix_sum -- inclusive scan of 64-bit signed integers.
 *
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *  System V AMD64 ABI:  %rdi = n, %rsi = a, %rdx = out
 *
 *  Strategy
 *  --------
 *  All ymm registers are caller-saved under the SysV ABI, no callee-saved
 *  register is touched, no stack frame is created and nothing is called.
 *
 *  The first (n % 4) elements are accumulated with scalar code, so the
 *  remaining work is a multiple of 4 elements.  The vector body works on
 *  groups of four `long` (one ymm).  %ymm2 holds the running sum replicated
 *  over all four lanes.
 *
 *  For a group v = [v0 v1 v2 v3]:
 *
 *      s = v + (v << 8 bytes)     (VPSLLDQ works per 128-bit lane)
 *          = [v0, v0+v1, v2, v2+v3]
 *      o = s + [0 0 s1 s1]        (cross-128-bit-lane step, s1 = v0+v1)
 *          = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
 *
 *  o[3] is the sum of the whole group; it is broadcast and added to the
 *  running total, and the (old) running total is added to o before storing.
 *  The carry recurrence is thus a single dependent add per group.
 */

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:

    /* ---- scalar prologue: handle the first n % 4 elements ---- */
    movq    %rdi, %rcx
    andq    $3, %rcx                /* rcx = n % 4                        */
    subq    %rcx, %rdi              /* rdi = n - (n % 4)  (multiple of 4) */
    xorl    %eax, %eax              /* s = 0                              */

    testq   %rcx, %rcx
    je      .Lpro_done

    .p2align 4
.Lpro_loop:
    addq    (%rsi), %rax
    addq    $8, %rsi
    movq    %rax, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jne     .Lpro_loop

.Lpro_done:
    vpbroadcastq %rax, %ymm2        /* %ymm2 = carry = [s,s,s,s] */

    testq   %rdi, %rdi
    je      .Ldone

    cmpq    $16, %rdi               /* at least 16 elements -> big loop */
    jb      .Lsmall

    .p2align 4
.Lbig:
    /* ---------- group 0 : source/dest offset 0 ---------- */
    vmovdqu      (%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1         /* [0, v0, 0, v2]                */
    vpaddq       %ymm1, %ymm0, %ymm0      /* [v0, v0+v1, v2, v2+v3]        */
    vpermq       $0x55, %ymm0, %ymm1      /* broadcast v0+v1               */
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1   /* [0, 0, v0+v1, v0+v1]     */
    vpaddq       %ymm1, %ymm0, %ymm0      /* prefix sum inside the group   */
    vpermq       $0xFF, %ymm0, %ymm1      /* broadcast group total         */
    vpaddq       %ymm2, %ymm0, %ymm0      /* add old carry                 */
    vmovdqu      %ymm0, (%rdx)
    vpaddq       %ymm1, %ymm2, %ymm2      /* carry += group total          */

    /* ---------- group 1 : offset 32 ---------- */
    vmovdqu      32(%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0xFF, %ymm0, %ymm1
    vpaddq       %ymm2, %ymm0, %ymm0
    vmovdqu      %ymm0, 32(%rdx)
    vpaddq       %ymm1, %ymm2, %ymm2

    /* ---------- group 2 : offset 64 ---------- */
    vmovdqu      64(%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0xFF, %ymm0, %ymm1
    vpaddq       %ymm2, %ymm0, %ymm0
    vmovdqu      %ymm0, 64(%rdx)
    vpaddq       %ymm1, %ymm2, %ymm2

    /* ---------- group 3 : offset 96 ---------- */
    vmovdqu      96(%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0xFF, %ymm0, %ymm1
    vpaddq       %ymm2, %ymm0, %ymm0
    vmovdqu      %ymm0, 96(%rdx)
    vpaddq       %ymm1, %ymm2, %ymm2

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lbig

    /* ---- remaining 0..12 elements, still a multiple of 4 ---- */
.Lsmall:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lsmall_loop:
    vmovdqu      (%rsi), %ymm0
    vpslldq      $8, %ymm0, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0x55, %ymm0, %ymm1
    vperm2i128   $0x08, %ymm1, %ymm1, %ymm1
    vpaddq       %ymm1, %ymm0, %ymm0
    vpermq       $0xFF, %ymm0, %ymm1
    vpaddq       %ymm2, %ymm0, %ymm0
    vmovdqu      %ymm0, (%rdx)
    vpaddq       %ymm1, %ymm2, %ymm2

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jne     .Lsmall_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum

    .section    .note.GNU-stack,"",@progbits

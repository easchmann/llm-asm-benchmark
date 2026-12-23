/*  void prefix_sum(long n, const long *a, long *out);
 *
 *  x86-64 System V ABI:   n = %rdi   a = %rsi   out = %rdx
 *  GNU as, AT&T syntax.  AVX2 for 4-element blocks, SSE2/AVX for the tail.
 *
 *  out[i] = a[0] + a[1] + ... + a[i]
 *
 *  The running sum is kept broadcast over the four 64-bit lanes of %ymm7.
 *
 *  Main loop: 16 elements at a time; four independent local inclusive scans
 *  (PREFIX4), then add the running sum, store, and fold the block total
 *  (last lane of each block) back into the running sum.
 *
 *  Tail: 4-wide (ymm) -> 2-wide (xmm) -> scalar.
 *
 *  NOTE: vpsllq shifts inside each 64-bit lane and thus CANNOT move x0 into
 *  the high lane of a 2-element vector.  vpslldq (byte shift) is needed.
 */

    .text

/* ----------------------------------------------------------------------
 * PREFIX4  \s \t1 \t2
 *   in   \s = [x0 x1 x2 x3]   (4 x int64, lane 0 = x0, overwritten in place)
 *   out  \s = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *   \t1, \t2 = scratch
 * ----------------------------------------------------------------------
 */
    .macro PREFIX4 s, t1, t2
        vpslldq  $8,     \s,  \t1      /* [0 x0 | 0 x2]                     */
        vpaddq   \t1,    \s,  \s       /* [x0, x0+x1 | x2, x2+x3]           */
        vpermq   $0x55,  \s,  \t1      /* broadcast lane 1 ( = x0+x1 )      */
        vpaddq   \t1,    \s,  \t2      /* high half done                    */
        vpblendd $0xF0,  \t2, \s, \s   /* low half of \s, high half of \t2  */
    .endm

    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    test    %rdi, %rdi
    jle     .Ldone

    vpxor   %ymm7, %ymm7, %ymm7        /* ymm7 = [s s s s],  s = 0         */

    mov     %rdi, %r8
    and     $15,  %r8                   /* r8  = n % 16  (tail elements)    */
    shr     $4,   %rdi                  /* rdi = n / 16  (block counter)    */

    test    %rdi, %rdi
    jz      .Ltail4

    .p2align 4
.Lmain:
    /* ---- load 16 elements ------------------------------------------ */
    vmovdqu 0(%rsi),   %ymm0
    vmovdqu 32(%rsi),  %ymm1
    vmovdqu 64(%rsi),  %ymm2
    vmovdqu 96(%rsi),  %ymm3
    add     $128, %rsi

    /* ---- per-block inclusive scans (all independent -> pipelined) --- */
    PREFIX4 %ymm0, %ymm4, %ymm5
    PREFIX4 %ymm1, %ymm4, %ymm5
    PREFIX4 %ymm2, %ymm4, %ymm5
    PREFIX4 %ymm3, %ymm4, %ymm5

    /* ---- add running sum, store, propagate the block totals --------- */
    vpaddq  %ymm7, %ymm0, %ymm6         /* out0 = p0 + s                  */
    vmovdqu %ymm6, 0(%rdx)
    vpermq  $0xFF, %ymm0, %ymm4         /* broadcast T0 = p0[3]           */
    vpaddq  %ymm4, %ymm7, %ymm7         /* s += T0                        */

    vpaddq  %ymm7, %ymm1, %ymm6
    vmovdqu %ymm6, 32(%rdx)
    vpermq  $0xFF, %ymm1, %ymm4
    vpaddq  %ymm4, %ymm7, %ymm7

    vpaddq  %ymm7, %ymm2, %ymm6
    vmovdqu %ymm6, 64(%rdx)
    vpermq  $0xFF, %ymm2, %ymm4
    vpaddq  %ymm4, %ymm7, %ymm7

    vpaddq  %ymm7, %ymm3, %ymm6
    vmovdqu %ymm6, 96(%rdx)
    vpermq  $0xFF, %ymm3, %ymm4
    vpaddq  %ymm4, %ymm7, %ymm7

    add     $128, %rdx
    dec     %rdi
    jnz     .Lmain

/* ---------------- tail: 0..15 elements left ------------------------- */
.Ltail4:                                /* 4 elements at a time           */
    cmp     $4, %r8
    jb      .Ltail2
    vmovdqu 0(%rsi), %ymm0
    PREFIX4 %ymm0, %ymm4, %ymm5
    vpaddq  %ymm7, %ymm0, %ymm6
    vmovdqu %ymm6, 0(%rdx)
    vpermq  $0xFF, %ymm0, %ymm4
    vpaddq  %ymm4, %ymm7, %ymm7
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %r8
    jmp     .Ltail4

.Ltail2:                                /* 2 elements at a time           */
    cmp     $2, %r8
    jb      .Ltail1
    vmovdqu 0(%rsi), %xmm0              /* [x0 x1], x0 in the low lane    */
    vpslldq $8, %xmm0, %xmm1            /* [0  x0]  (byte shift!)         */
    vpaddq  %xmm1, %xmm0, %xmm0         /* [x0, x0+x1]                    */
    vpaddq  %xmm7, %xmm0, %xmm0         /* + s in both lanes              */
    vmovdqu %xmm0, 0(%rdx)
    vpunpckhqdq %xmm0, %xmm0, %xmm7     /* xmm7 = [s_new s_new]           */
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %r8
    jmp     .Ltail2

.Ltail1:                                /* 1 element at a time            */
    test    %r8, %r8
    jz      .Ldone
    vmovq   %xmm7, %r10                 /* running sum in a GPR           */
.Lscalar:
    mov     0(%rsi), %r11
    add     %r11, %r10
    mov     %r10, 0(%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits

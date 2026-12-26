/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:  rdi = n, rsi = a, rdx = out
 *
 * Vectorised inclusive scan, 4 lanes of 64-bit per AVX2 register.
 *
 * Local 4-element scan of one vector v = (a0,a1,a2,a3):
 *
 *     vpslldq $8, v, t          t = ( 0, a0,  0, a2)   (per 128-bit lane)
 *     vpaddq   t, v, v          v = (a0, a0+a1, a2, a2+a3)
 *     vpermq   $0x55, v, t      t = (t,t,t,t)  with t = a0+a1
 *     vperm2i128 $0x08, t,t,t   t = (0,0,t,t)
 *     vpaddq   t, v, v          v = scan4  (inclusive)
 *
 * The running carry is kept as a broadcast AVX register (all lanes equal),
 * so the cross-vector dependency costs one add per 4 elements off the
 * critical path; the carry chain for a 16-element block is just
 * carry -> (carry + t0 + t1 + t2 + t3).
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        vpxor   %ymm6, %ymm6, %ymm6           /* carry = 0 (all lanes)  */
        movq    %rdi, %rax                    /* elements still to do   */

        cmpq    $16, %rax
        jb      .Ltail

        .p2align 4
.Lloop16:
        vmovdqu  0(%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1
        vmovdqu 64(%rsi), %ymm2
        vmovdqu 96(%rsi), %ymm3

        /* ---------- vector 0 : a[0..3] ---------- */
        vpslldq $8, %ymm0, %ymm4
        vpaddq  %ymm4, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0           /* s0                    */
        vpermq  $0xFF, %ymm0, %ymm4           /* b0 = sum(a[0..3])     */
        vpaddq  %ymm6, %ymm0, %ymm0           /* out[0..3] = s0 + carry */
        vmovdqu %ymm0, 0(%rdx)
        vpaddq  %ymm4, %ymm6, %ymm7           /* q1 = carry + b0       */

        /* ---------- vector 1 : a[4..7] ---------- */
        vpslldq $8, %ymm1, %ymm4
        vpaddq  %ymm4, %ymm1, %ymm1
        vpermq  $0x55, %ymm1, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm1, %ymm1           /* s1                    */
        vpermq  $0xFF, %ymm1, %ymm4           /* b1                    */
        vpaddq  %ymm7, %ymm1, %ymm1
        vmovdqu %ymm1, 32(%rdx)
        vpaddq  %ymm4, %ymm7, %ymm7           /* q2 = q1 + b1          */

        /* ---------- vector 2 : a[8..11] ---------- */
        vpslldq $8, %ymm2, %ymm4
        vpaddq  %ymm4, %ymm2, %ymm2
        vpermq  $0x55, %ymm2, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm2, %ymm2           /* s2                    */
        vpermq  $0xFF, %ymm2, %ymm4           /* b2                    */
        vpaddq  %ymm7, %ymm2, %ymm2
        vmovdqu %ymm2, 64(%rdx)
        vpaddq  %ymm4, %ymm7, %ymm7           /* q3 = q2 + b2          */

        /* ---------- vector 3 : a[12..15] ---------- */
        vpslldq $8, %ymm3, %ymm4
        vpaddq  %ymm4, %ymm3, %ymm3
        vpermq  $0x55, %ymm3, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm3, %ymm3           /* s3                    */
        vpermq  $0xFF, %ymm3, %ymm4           /* b3                    */
        vpaddq  %ymm7, %ymm3, %ymm3
        vmovdqu %ymm3, 96(%rdx)
        vpaddq  %ymm4, %ymm7, %ymm6           /* new carry = q3 + b3   */

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lloop16

.Ltail:
        /* at most 15 elements remain */
        cmpq    $8, %rax
        jb      .Ltail4

        /* ---------- 8 elements ---------- */
        vmovdqu  0(%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1

        vpslldq $8, %ymm0, %ymm4
        vpaddq  %ymm4, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0
        vpermq  $0xFF, %ymm0, %ymm4
        vpaddq  %ymm6, %ymm0, %ymm0
        vmovdqu %ymm0, 0(%rdx)
        vpaddq  %ymm4, %ymm6, %ymm7

        vpslldq $8, %ymm1, %ymm4
        vpaddq  %ymm4, %ymm1, %ymm1
        vpermq  $0x55, %ymm1, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm1, %ymm1
        vpermq  $0xFF, %ymm1, %ymm4
        vpaddq  %ymm7, %ymm1, %ymm1
        vmovdqu %ymm1, 32(%rdx)
        vpaddq  %ymm4, %ymm7, %ymm6

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rax

.Ltail4:
        cmpq    $4, %rax
        jb      .Lscalar

        /* ---------- 4 elements ---------- */
        vmovdqu  0(%rsi), %ymm0

        vpslldq $8, %ymm0, %ymm4
        vpaddq  %ymm4, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm5
        vperm2i128 $0x08, %ymm5, %ymm5, %ymm5
        vpaddq  %ymm5, %ymm0, %ymm0
        vpermq  $0xFF, %ymm0, %ymm4
        vpaddq  %ymm6, %ymm0, %ymm0
        vmovdqu %ymm0, 0(%rdx)
        vpaddq  %ymm4, %ymm6, %ymm6

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rax

.Lscalar:
        vmovq   %xmm6, %rcx                  /* scalar carry            */
.Lsloop:
        testq   %rax, %rax
        je      .Ldone
        addq    (%rsi), %rcx
        movq    %rcx, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jmp     .Lsloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits

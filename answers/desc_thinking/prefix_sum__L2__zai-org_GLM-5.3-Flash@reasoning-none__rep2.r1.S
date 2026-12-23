/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]        (0 <= i < n)
 *
 * GNU as, AT&T syntax, System V AMD64, Linux.
 *
 * Algorithm:
 *   The array is walked in 4-element blocks. For each block an inclusive
 *   scan is computed inside ymm registers:
 *
 *     A = [a0, a1, a2, a3]
 *     per-lane pairwise scan (vpslldq + vpaddq):  E = [a0, a0+a1 | a2, a2+a3]
 *     broadcast cross-lane carry F = E1 = a0+a1   (vpermq $0x55)
 *     E + F = H = [*, *, a2+F, (a2+a3)+F]          (vpaddq)
 *     blend: lower qwords from E, upper from H ->
 *            S = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]  (vpblendd $0x0F)
 *
 *   Blend direction note: for VPBLENDD a set immediate bit selects the
 *   dword from the *first* source operand in AT&T syntax (Intel's src2),
 *   a clear bit from the second source operand. Hence $0x0F takes the two
 *   low qwords from E and the two high qwords from H.
 *
 *   The carry vector (sum of all previous blocks, replicated to all four
 *   lanes) is added to the in-block scan, the block is stored, and the new
 *   carry is the last output element broadcast to all lanes (vpermq $0xFF).
 *   The last (n & 3) elements are finished with a scalar loop.
 */

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */

    mov     %rdi, %rcx              /* rcx = n                                */
    and     $3, %ecx                /* rcx = n & 3  (elements for scalar tail) */
    shr     $2, %rdi                /* rdi = n >> 2 (number of 4-wide blocks)  */

    vpxor   %ymm3, %ymm3, %ymm3     /* carry-in vector = 0                     */

    test    %rdi, %rdi
    jz      .Ltail_prep

    /* ---------- AVX2 main loop: 4 elements per iteration ---------- */
    .p2align 4
.Lmain_loop:
    vmovdqu     (%rsi), %ymm0               /* A = [a0, a1, a2, a3]             */
    vpslldq     $8, %ymm0, %ymm1            /* [0, a0, 0, a2] (per-lane shift)  */
    vpaddq      %ymm1, %ymm0, %ymm0         /* E = [a0, a0+a1, a2, a2+a3]       */
    vpermq      $0x55,  %ymm0, %ymm1        /* [F, F, F, F],  F = a0+a1         */
    vmovdqa     %ymm0,  %ymm2               /* save E                           */
    vpaddq      %ymm1,  %ymm0, %ymm0        /* H = [*, *, a2+F, (a2+a3)+F]      */
    vpblendd    $0x0F,  %ymm2, %ymm0, %ymm0 /* S = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
    vpaddq      %ymm3,  %ymm0, %ymm0        /* out = S + carry (previous blocks) */
    vmovdqu     %ymm0,  (%rdx)              /* store out[i .. i+3]              */
    vpermq      $0xFF,  %ymm0, %ymm3        /* carry = broadcast(out[i+3])      */
    add         $32,    %rsi
    add         $32,    %rdx
    dec         %rdi
    jne         .Lmain_loop

.Ltail_prep:
    movq        %xmm3, %rax                 /* scalar carry = last block total  */
    test        %rcx, %rcx
    jz          .Ldone

    /* ---------- scalar loop for the last (n & 3) elements ---------- */
.Ltail_loop:
    mov     (%rsi), %r8                     /* load a[i]                        */
    add     %rax,  %r8                      /* out[i] = running total + a[i]    */
    mov     %r8,   (%rdx)                   /* store out[i]                     */
    mov     %r8,   %rax                     /* running total = out[i]           */
    add     $8,    %rsi
    add     $8,    %rdx
    dec     %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum

    /* mark stack as non-executable */
    .section .note.GNU-stack,"",@progbits

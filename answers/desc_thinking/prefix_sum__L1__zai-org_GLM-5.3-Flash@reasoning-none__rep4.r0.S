/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i] for i = 0 .. n-1.
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out.
 *
 * Strategy: the main loop consumes 4 int64 values per iteration.
 *   - The low 128-bit lane and the high 128-bit lane are each scanned
 *     independently (one pslldq + one paddq per lane).
 *   - The running carry (sum of all earlier elements) is kept as a
 *     broadcast [C, C] in xmm3 and added to both half-results.
 *   - The high half is finalized by adding the broadcast of the
 *     in-block partial sum (carry + a[i] + a[i+1]).
 *   - The next carry is the broadcast of the last produced element.
 * A scalar loop covers the 0..3 leftover elements.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        test    %rdi, %rdi
        jle     .Ldone                    /* defensive: n <= 0 -> nothing to do */

        mov     %rdi, %rax
        and     $3, %rax                  /* rax = n & 3 : scalar tail count      */
        mov     %rdi, %rcx
        and     $-4, %rcx                 /* rcx = 4 * (n / 4) : vector count      */

        vpxor   %xmm3, %xmm3, %xmm3       /* xmm3 = [carry, carry] = 0            */

        test    %rcx, %rcx
        jz      .Ltail

        .p2align 5
.Lloop4:
        vmovdqu (%rsi), %ymm0             /* ymm0 = [a_i, a_i+1 | a_i+2, a_i+3]    */
        vextracti128 $1, %ymm0, %xmm1     /* xmm1 = [a_i+2, a_i+3]                 */

        vpslldq $8, %xmm0, %xmm2          /* xmm2 = [0, a_i]                       */
        vpaddq  %xmm2, %xmm0, %xmm0       /* xmm0 = [a_i, a_i + a_i+1]             */
        vpslldq $8, %xmm1, %xmm2          /* xmm2 = [0, a_i+2]                     */
        vpaddq  %xmm2, %xmm1, %xmm1       /* xmm1 = [a_i+2, a_i+2 + a_i+3]         */

        vpaddq  %xmm3, %xmm0, %xmm0       /* low pair  = [q0, q1]                  */
        vpunpckhqdq %xmm0, %xmm0, %xmm2   /* xmm2 = [q1, q1]  (q1 = carry + a_i + a_i+1) */
        vpaddq  %xmm2, %xmm1, %xmm1       /* high pair = [q2, q3]                  */

        vmovdqu %xmm0, (%rdx)
        vmovdqu %xmm1, 16(%rdx)

        vpunpckhqdq %xmm1, %xmm1, %xmm3   /* xmm3 = [q3, q3] : new running sum     */

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rcx
        jnz     .Lloop4

.Ltail:
        vmovq   %xmm3, %r9                /* r9 = scalar running sum c             */
        test    %rax, %rax
        jz      .Ldone
.Lloop1:
        mov     (%rsi), %r8
        add     %r8, %r9                  /* c += a[i]                             */
        mov     %r9, (%rdx)               /* out[i] = c                            */
        add     $8, %rsi
        add     $8, %rdx
        dec     %rax
        jnz     .Lloop1
.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits

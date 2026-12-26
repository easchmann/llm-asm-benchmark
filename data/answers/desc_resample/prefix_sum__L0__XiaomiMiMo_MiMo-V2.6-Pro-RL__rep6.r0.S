/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a,  rdx = out
 *
 * out[i] = a[0] + a[1] + ... + a[i]   (64 bit modular arithmetic)
 *
 * Strategy
 * --------
 * The main loop processes 8 elements per iteration (two 256-bit vectors).
 *
 * For a vector x = [x0 x1 x2 x3] the inclusive prefix sum *inside* the
 * vector needs only 4 instructions (2 rounds of "shift + add"):
 *
 *      vpslldq $8      -> [  0     x0    0     x2   ]
 *      vpaddq          -> [ x0    x0+x1  x2    x2+x3]
 *      vperm2i128 $0x08-> [  0     0     x0    x0+x1]
 *      vpaddq          -> [ x0    x0+x1  x0+x1+x2  x0+x1+x2+x3 ]
 *
 * The second vector is chained onto the first one by adding the
 * broadcast sum of the first four elements.  The broadcast running carry
 * (ymm14) is added to both vectors and then updated from the total sum of
 * the eight elements.  All this leaves the loop carried dependency at a
 * single vpaddq, so chunks are otherwise independent and can overlap.
 *
 * The trailing 0..7 elements are finished with scalar code.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor   %ymm14, %ymm14, %ymm14         /* ymm14 = running carry (all lanes) */

        mov     %rdi, %rax
        and     $-8, %rax                      /* elements taken by the vector loop */
        xor     %r8d, %r8d                     /* element index */
        test    %rax, %rax
        je      .Ltail

        .p2align 4
.Lloop:
        /* --- load a[i .. i+7] --- */
        vmovdqu (%rsi,%r8,8), %ymm0            /* x0 = a[i .. i+3]   */
        vmovdqu 32(%rsi,%r8,8), %ymm1          /* x1 = a[i+4 .. i+7] */

        /* --- inclusive prefix sum inside x0 --- */
        vpslldq     $8, %ymm0, %ymm2           /* [0, x0_0, 0, x0_2]            */
        vpaddq      %ymm2, %ymm0, %ymm0        /* [x0, x0+x1, x2, x2+x3]        */
        vperm2i128  $0x08, %ymm0, %ymm0, %ymm2 /* [0, 0, x0, x0+x1]             */
        vpaddq      %ymm2, %ymm0, %ymm0        /* p0 = prefix of a[i .. i+3]    */

        /* --- inclusive prefix sum inside x1 --- */
        vpslldq     $8, %ymm1, %ymm2
        vpaddq      %ymm2, %ymm1, %ymm1
        vperm2i128  $0x08, %ymm1, %ymm1, %ymm2
        vpaddq      %ymm2, %ymm1, %ymm1        /* p1 = prefix of a[i+4 .. i+7]  */

        /* --- chain the two halves and the running carry --- */
        vpermq  $0xFF, %ymm0, %ymm2            /* broadcast sum(a[i .. i+3])    */
        vpaddq  %ymm2, %ymm1, %ymm3            /* q = [.., sum(a[i .. i+7])]    */
        vpaddq  %ymm14, %ymm0, %ymm0           /* out[i .. i+3]  = p0 + carry   */
        vpaddq  %ymm14, %ymm3, %ymm1           /* out[i+4 .. i+7]= q  + carry   */
        vmovdqu %ymm0, (%rdx,%r8,8)
        vmovdqu %ymm1, 32(%rdx,%r8,8)

        vpermq  $0xFF, %ymm3, %ymm2            /* broadcast sum of these 8      */
        vpaddq  %ymm2, %ymm14, %ymm14          /* carry += sum of these 8       */

        add     $8, %r8
        cmp     %rax, %r8
        jb      .Lloop

.Ltail:
        /* --- trailing elements (0..7) in scalar code --- */
        vmovq   %xmm14, %r9                    /* scalar copy of the carry      */
.Ltailloop:
        cmp     %rdi, %r8
        jge     .Ldone
        mov     (%rsi,%r8,8), %rcx
        add     %rcx, %r9
        mov     %r9, (%rdx,%r8,8)
        inc     %r8
        jmp     .Ltailloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits

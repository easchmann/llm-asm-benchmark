/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + ... + a[i]   for i = 0 .. n-1
 *
 * GNU assembler, AT&T syntax, x86-64 System V, Linux.
 * Uses AVX2 only (no AVX-512). Does not call anything. No stack use.
 *
 * Algorithm:
 *   - Main loop handles 8 elements per iteration as two ymm vectors of
 *     4 qwords.  Each 4-qword group is scanned with two levels of
 *     shift-and-add plus dword blends; the second group then gets the
 *     first group's final sum added, and the group's final sum is kept
 *     as the carry for the next block (all stays in vector registers).
 *
 *   Per 4 qwords u = [u0,u1,u2,u3]:
 *       r = u + [u0,u0,u1,u2]  (blend lane0 back to u0) -> p
 *       q = p + [p0,p0,p0,p1]  (blend lanes 0,1 back)   -> inclusive scan of u
 *
 *   - Tail (n mod 8 elements) is done one element at a time with a
 *     scalar running sum extracted from the carry vector.
 *
 * Registers:
 *   rdi = n (kept), rsi = current &a[i], rdx = current &out[i]
 *   rax = full-block count / tail scratch,  r9 = tail element count
 *   r8  = scalar running sum (tail),        rcx = tail counter
 *   ymm0/ymm1 = block halves, ymm2/ymm3 = temps
 *   ymm4 = carry (sum of all previous elements, broadcast)
 *   ymm5 = s3 broadcast (offset added to second half)
 */
        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor   %ymm4, %ymm4, %ymm4             /* carry vector, initially 0 */

        mov     %rdi, %rax
        shr     $3, %rax                        /* number of full 8-element blocks */
        mov     %rdi, %r9
        and     $7, %r9                         /* tail count = n mod 8 */

        test    %rax, %rax
        je      .Ltail

        .p2align 4
.Lblock:                                        /* process 8 elements */
        vmovdqu (%rsi), %ymm0                   /* u = x0..x3 */
        vmovdqu 32(%rsi), %ymm1                 /* v = x4..x7 */

        /* ---- inclusive scan of ymm0 ---- */
        vpermq   $0x90, %ymm0, %ymm2            /* t = [u0, u0, u1, u2] */
        vpaddq   %ymm2, %ymm0, %ymm3            /* r = [2u0, u0+u1, u1+u2, u2+u3] */
        vpblendd $0x03, %ymm0, %ymm3, %ymm0     /* p = [u0, u0+u1, u1+u2, u2+u3] */
        vpermq   $0x40, %ymm0, %ymm2            /* t = [p0, p0, p0, p1] */
        vpaddq   %ymm2, %ymm0, %ymm3
        vpblendd $0x0F, %ymm0, %ymm3, %ymm0     /* [u0, u0+u1, u0+u1+u2, u0+u1+u2+u3] */

        vpaddq   %ymm4, %ymm0, %ymm0            /* add carry from previous blocks: s0..s3 */
        vpermq   $0xFF, %ymm0, %ymm5            /* s3 broadcast */

        /* ---- inclusive scan of ymm1 ---- */
        vpermq   $0x90, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpblendd $0x03, %ymm1, %ymm3, %ymm1
        vpermq   $0x40, %ymm1, %ymm2
        vpaddq   %ymm2, %ymm1, %ymm3
        vpblendd $0x0F, %ymm1, %ymm3, %ymm1

        vpaddq   %ymm5, %ymm1, %ymm1            /* s4..s7 = local scan + s3 */
        vpermq   $0xFF, %ymm1, %ymm4            /* carry for next block = s7 */

        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)

        add     $64, %rsi
        add     $64, %rdx
        dec     %rax
        jnz     .Lblock

        /* ---- scalar tail: r9 = n mod 8 elements ---- */
.Ltail:
        test    %r9, %r9
        je      .Ldone
        vmovq   %xmm4, %r8                      /* scalar running sum */
        mov     %r9, %rcx
.Ltail_loop:
        mov     (%rsi), %rax
        add     %rax, %r8
        mov     %r8, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, . - prefix_sum

        .section .note.GNU-stack,"",@progbits

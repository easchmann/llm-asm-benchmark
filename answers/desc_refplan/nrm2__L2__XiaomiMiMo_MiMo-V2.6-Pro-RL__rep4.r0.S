/* double nrm2(long n, const double *x);
 *
 * Returns ||x||_2 = sqrt(sum_i x[i]^2).
 *
 * System V AMD64 ABI:  n = rdi, x = rsi, return value in xmm0.
 * Only caller-saved registers are used; nothing is saved on the stack.
 *
 * Structure:
 *   - 4-wide AVX loop over  x[0 .. (n & ~3)-1]  accumulating squares.
 *   - horizontal reduction of the 4 accumulator lanes into one scalar.
 *   - scalar loop over the remaining tail elements.
 *   - scalar square root of the total.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .align  16
nrm2:
        vpxor       %ymm0, %ymm0, %ymm0       /* ymm0 = zeroed accumulator     */

        movq        %rdi, %rax
        andq        $-4, %rax                 /* rax = n & ~3 (vector bound)   */
        xorl        %ecx, %ecx                /* i = 0, rcx zero-extended      */

        testq       %rax, %rax
        je          .Lnrm2_reduce             /* no full 4-block: n = 1..3     */

        .align  16
.Lnrm2_vector:
        vmovupd     (%rsi,%rcx,8), %ymm1      /* ymm1 = x[i..i+3], unaligned   */
        vmulpd      %ymm1, %ymm1, %ymm1       /* squares                       */
        vaddpd      %ymm1, %ymm0, %ymm0       /* accumulate                    */
        addq        $4, %rcx
        cmpq        %rax, %rcx
        jb          .Lnrm2_vector

.Lnrm2_reduce:
        vextractf128 $1, %ymm0, %xmm1         /* xmm1 = upper 2 lanes          */
        vaddpd      %xmm1, %xmm0, %xmm0       /* xmm0 = [p0+p2, p1+p3]         */
        vunpckhpd   %xmm0, %xmm0, %xmm1       /* xmm1[63:0] = p1+p3            */
        vaddsd      %xmm1, %xmm0, %xmm0       /* xmm0[63:0] = full sum         */

        cmpq        %rdi, %rcx
        jae         .Lnrm2_sqrt               /* no tail left                  */

        .align  16
.Lnrm2_scalar:
        vmovsd      (%rsi,%rcx,8), %xmm1
        vmulsd      %xmm1, %xmm1, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        addq        $1, %rcx
        cmpq        %rdi, %rcx
        jb          .Lnrm2_scalar

.Lnrm2_sqrt:
        vsqrtsd     %xmm0, %xmm0, %xmm0       /* xmm0[63:0] = sqrt(total)      */
        vzeroupper                            /* clean upper YMM state         */
        ret

        .size   nrm2, .-nrm2

        .section        .note.GNU-stack,"",@progbits

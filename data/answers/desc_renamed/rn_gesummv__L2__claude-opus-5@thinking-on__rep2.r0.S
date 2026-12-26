/* call-id: 386272 */
/* out = a1 * P * xv + b2 * Q * xv
 *
 * System V AMD64 argument mapping:
 *   %rdi  = out   (double *)
 *   %rsi  = Q     (const double *)
 *   %xmm0 = b2    (double)
 *   %rdx  = n     (long)
 *   %rcx  = work  (double *)
 *   %r8   = P     (const double *)
 *   %xmm1 = a1    (double)
 *   %r9   = xv    (const double *)
 *
 * Matrices are column-major: M(i,j) = M[j*n + i]
 */

        .text
        .globl  combo_matvec
        .type   combo_matvec, @function

/* ------------------------------------------------------------------
 * MATVEC dst, mat :  dst[0..n-1] = mat * xv   (column-major gaxpy)
 *
 * Inputs : \dst = destination pointer (register)
 *          \mat = matrix base pointer (register)
 *          %rdx = n, %r9 = xv, %r10 = n*8, %r11 = n & ~3
 * Clobbers: %rax, %r12, %r13, %ymm2, %ymm3, %ymm4
 * ------------------------------------------------------------------ */
        .macro  MATVEC dst, mat
        /* zero the destination vector */
        xorq    %rax, %rax
        vxorpd  %xmm2, %xmm2, %xmm2
1:      cmpq    %r11, %rax
        jge     2f
        vmovupd %ymm2, (\dst,%rax,8)
        addq    $4, %rax
        jmp     1b
2:      cmpq    %rdx, %rax
        jge     3f
        vmovsd  %xmm2, (\dst,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* loop over columns j = 0 .. n-1 */
        movq    \mat, %r12              /* pointer to current column   */
        xorq    %r13, %r13              /* j                           */
4:      cmpq    %rdx, %r13
        jge     9f
        vbroadcastsd (%r9,%r13,8), %ymm3        /* xv[j] in all lanes  */
        xorq    %rax, %rax
5:      cmpq    %r11, %rax
        jge     6f
        vmovupd (%r12,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (\dst,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (\dst,%rax,8)
        addq    $4, %rax
        jmp     5b
6:      cmpq    %rdx, %rax
        jge     7f
        vmovsd  (%r12,%rax,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (\dst,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (\dst,%rax,8)
        incq    %rax
        jmp     6b
7:      addq    %r10, %r12              /* next column                 */
        incq    %r13
        jmp     4b
9:
        .endm

combo_matvec:
        testq   %rdx, %rdx
        jle     .Lret

        pushq   %r12
        pushq   %r13

        leaq    0(,%rdx,8), %r10        /* n * 8 bytes per column       */
        movq    %rdx, %r11
        andq    $-4, %r11               /* vectorized element count     */

        /* broadcast the scalars (xmm0 = b2, xmm1 = a1) */
        vbroadcastsd %xmm1, %ymm14      /* a1 */
        vbroadcastsd %xmm0, %ymm15      /* b2 */

        /* work = P * xv */
        MATVEC  %rcx, %r8

        /* out  = Q * xv */
        MATVEC  %rdi, %rsi

        /* out = a1*work + b2*out */
        xorq    %rax, %rax
.Lcomb_v:
        cmpq    %r11, %rax
        jge     .Lcomb_s
        vmovupd (%rcx,%rax,8), %ymm4
        vmulpd  %ymm14, %ymm4, %ymm4
        vmovupd (%rdi,%rax,8), %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rdi,%rax,8)
        addq    $4, %rax
        jmp     .Lcomb_v
.Lcomb_s:
        cmpq    %rdx, %rax
        jge     .Lcomb_end
        vmovsd  (%rcx,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  (%rdi,%rax,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rax,8)
        incq    %rax
        jmp     .Lcomb_s
.Lcomb_end:

        popq    %r13
        popq    %r12
        vzeroupper
.Lret:
        ret

        .size   combo_matvec, .-combo_matvec
        .section .note.GNU-stack,"",@progbits

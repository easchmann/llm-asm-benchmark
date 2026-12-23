/* call-id: 516851 */
/* void trmv(long n, const double *L, const double *x, double *y)
 *   y = L * x,  L lower-triangular (row-major, n x n), strictly upper part ignored.
 *
 *   rdi = n, rsi = L, rdx = x, rcx = y
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r8               /* r8 = row stride in bytes = n*8 */
        shl     $3, %r8
        xor     %r9, %r9                /* r9 = i = 0                     */
        mov     %rsi, %r10              /* r10 = pointer to row i of L    */

        .align  16
.Lrow:
        lea     8(,%r9,8), %r11         /* r11 = lenb = (i+1)*8 bytes     */

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm4, %xmm4, %xmm4
        xor     %rax, %rax              /* byte offset within the row     */

        /* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
        mov     %r11, %rsi
        and     $-128, %rsi             /* rsi = lenb rounded down to 128 */
        jz      .Lafter16

        .align  16
.L16:
        vmovupd (%r10,%rax), %ymm1
        vmulpd  (%rdx,%rax), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        vmovupd 32(%r10,%rax), %ymm5
        vmulpd  32(%rdx,%rax), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd 64(%r10,%rax), %ymm6
        vmulpd  64(%rdx,%rax), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        vmovupd 96(%r10,%rax), %ymm7
        vmulpd  96(%rdx,%rax), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4

        add     $128, %rax
        cmp     %rsi, %rax
        jb      .L16

.Lafter16:
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        /* ---- 4 doubles (32 bytes) per iteration ---- */
        mov     %r11, %rsi
        and     $-32, %rsi              /* rsi = lenb rounded down to 32  */

        .align  16
.L4:
        cmp     %rsi, %rax
        jae     .L4done
        vmovupd (%r10,%rax), %ymm1
        vmulpd  (%rdx,%rax), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $32, %rax
        jmp     .L4
.L4done:

        /* ---- horizontal sum of ymm0 into xmm0 (scalar) ---- */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar remainder (0..3 elements) ---- */
        .align  16
.Ltail:
        cmp     %r11, %rax
        jae     .Lstore
        vmovsd  (%r10,%rax), %xmm1
        vmulsd  (%rdx,%rax), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rax
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r9,8)

        add     %r8, %r10               /* next row of L                  */
        inc     %r9
        cmp     %rdi, %r9
        jb      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits

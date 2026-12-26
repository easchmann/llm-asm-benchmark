/* call-id: 544583 */
/* y = L * x, L lower triangular n x n, row-major */
/* void trmv(long n, const double *L, const double *x, double *y) */
/*   rdi = n, rsi = L, rdx = x, rcx = y                           */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r8               /* n                      */
        xor     %r9, %r9                /* i = 0                  */
        mov     %rsi, %r10              /* row pointer = L + i*n  */

.Lrow:
        lea     1(%r9), %r11            /* remaining = i + 1      */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        xor     %eax, %eax              /* j = 0                  */

        cmp     $16, %r11
        jb      .Lskip16
.L16:
        vmovupd (%r10,%rax,8), %ymm4
        vmovupd 32(%r10,%rax,8), %ymm5
        vmovupd 64(%r10,%rax,8), %ymm6
        vmovupd 96(%r10,%rax,8), %ymm7
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
        vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
        vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $16, %rax
        sub     $16, %r11
        cmp     $16, %r11
        jae     .L16
.Lskip16:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        cmp     $4, %r11
        jb      .Lskip4
.L4:
        vmovupd (%r10,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %rax
        sub     $4, %r11
        cmp     $4, %r11
        jae     .L4
.Lskip4:
        /* horizontal sum of ymm0 -> xmm0 (scalar) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        test    %r11, %r11
        jz      .Lstore
.Lscalar:
        vmovsd  (%r10,%rax,8), %xmm4
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $1, %rax
        sub     $1, %r11
        jnz     .Lscalar

.Lstore:
        vmovsd  %xmm0, (%rcx,%r9,8)
        lea     (%r10,%r8,8), %r10      /* next row               */
        inc     %r9
        cmp     %r8, %r9
        jb      .Lrow

        vzeroupper
.Ldone:
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits

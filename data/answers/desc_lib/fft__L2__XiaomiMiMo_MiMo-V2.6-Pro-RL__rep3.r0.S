        .text
        .p2align 4
        .globl  fft
        .type   fft, @function
fft:
        /* long n, const double *tw, const double *x, double *y
           rdi = n, rsi = tw, rdx = x, rcx = y */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n                      */
        movq    %rsi, %r13              /* r13 = tw                     */
        movq    %rdx, %r14              /* r14 = x                      */
        movq    %rcx, %r15              /* r15 = y                      */

        testq   %r12, %r12
        jle     .Lret
        cmpq    $1, %r12
        je      .Ln1
        cmpq    $2, %r12
        je      .Ln2

        /*--------------------------------------------------------------
          n >= 4:  iterative radix-2 DIT Cooley-Tukey
            1) copy x -> y
            2) bit-reverse permutation of y
            3) butterflies for m = 2, 4, ..., n
               twiddle for index j of stage with m = 2h is tw[j*n/m]
          -------------------------------------------------------------*/

        /* ---- copy x -> y : 16*n bytes, 32 bytes per chunk ---------- */
        movq    %r12, %rax
        shlq    $4, %rax                /* bytes = 16*n                 */
        movq    %r14, %rsi
        movq    %r15, %rdi
.Lcopy:
        cmpq    $32, %rax
        jb      .Lcopy_tail
        vmovupd (%rsi), %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $32, %rax
        jmp     .Lcopy
.Lcopy_tail:
        testq   %rax, %rax
        jz      .Lrev_init
        vmovupd (%rsi), %xmm0
        vmovupd %xmm0, (%rdi)

        /* ---- bit-reversal permutation (in place on y) -------------- */
.Lrev_init:
        xorq    %rcx, %rcx              /* i = 0                        */
        xorq    %rdx, %rdx              /* j = rev(i)                   */
.Lrev:
        cmpq    %rdx, %rcx
        jae     .Lrev_next              /* swap only when i < j         */
        leaq    (%rcx,%rcx), %rsi       /* 2*i                          */
        leaq    (%rdx,%rdx), %rdi       /* 2*j                          */
        vmovupd (%r15,%rsi,8), %xmm0    /* y[i]                         */
        vmovupd (%r15,%rdi,8), %xmm1    /* y[j]                         */
        vmovupd %xmm1, (%r15,%rsi,8)
        vmovupd %xmm0, (%r15,%rdi,8)
.Lrev_next:
        movq    %r12, %rax
        shrq    $1, %rax                /* m = n/2                      */
.Lrev_m:
        testq   %rax, %rax
        jz      .Lrev_xor
        testq   %rdx, %rax
        jz      .Lrev_xor
        xorq    %rax, %rdx              /* j ^= m                       */
        shrq    $1, %rax                /* m >>= 1                      */
        jmp     .Lrev_m
.Lrev_xor:
        xorq    %rax, %rdx              /* j ^= m                       */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lrev

        /* ---- first stage (m = 2), twiddle = 1 ---------------------- */
        /* adjacent pairs (y[2i], y[2i+1]); 4 complex = 2 butterflies   */
        movq    %r15, %rsi
        movq    %r12, %rcx
        shrq    $2, %rcx                /* n/4 iterations               */
.Lstage1:
        vmovupd (%rsi), %ymm0           /* [a0, b0]                     */
        vmovupd 32(%rsi), %ymm1         /* [a1, b1]                     */
        vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   /* [a0, a1]             */
        vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   /* [b0, b1]             */
        vaddpd  %ymm3, %ymm2, %ymm4            /* [a0+b0, a1+b1]        */
        vsubpd  %ymm3, %ymm2, %ymm5            /* [a0-b0, a1-b1]        */
        vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   /* [s0, d0]             */
        vperm2f128 $0x31, %ymm5, %ymm4, %ymm7   /* [s1, d1]             */
        vmovupd %ymm6, (%rsi)
        vmovupd %ymm7, 32(%rsi)
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lstage1

        /* ---- remaining stages: h = 2, 4, ..., n/2 ------------------ */
        movq    $2, %r14                /* h = 2                        */
        movq    %r12, %rbx
        shrq    $2, %rbx                /* stride = n/(2h) = n/4        */
.Lstage:
        movq    %r12, %rax
        shrq    $1, %rax                /* n/2                          */
        cmpq    %rax, %r14
        ja      .Lret                   /* h > n/2 : finished           */
        movq    %r14, %rbp
        shlq    $4, %rbp                /* half block bytes = 16*h      */
        movq    %rbx, %r8
        shlq    $4, %r8                 /* 16*stride (twiddle spacing)  */
        leaq    (%r8,%r8), %r9          /* 32*stride (per j-step)       */
        movq    %rbx, %r10              /* blocks = stride              */
        movq    %r15, %rsi              /* pa (start of block)          */
.Lblock:
        leaq    (%rsi,%rbp), %rdi       /* pb = pa + 16*h               */
        movq    %r13, %rdx              /* twiddle pointer              */
        movq    %r14, %rcx
        shrq    $1, %rcx                /* h/2 vector iterations        */
.Lj:
        /* w = [twiddle_j , twiddle_{j+1}] */
        vmovupd (%rdx), %xmm0
        vmovupd (%rdx,%r8), %xmm1
        vperm2f128 $0x20, %ymm1, %ymm0, %ymm0   /* w                    */
        vpermilpd $5, %ymm0, %ymm1              /* w reversed within    */
                                                /* each 128-bit half    */
        vmovupd (%rsi), %ymm2                   /* a = y[k+j]           */
        vmovupd (%rdi), %ymm3                   /* b = y[k+j+h]         */
        vmulpd  %ymm0, %ymm3, %ymm4             /* p = b*w              */
        vmulpd  %ymm1, %ymm3, %ymm5             /* q = b*w_sw           */
        vunpcklpd %ymm5, %ymm4, %ymm6           /* r = [p0,q0,p2,q2]    */
        vunpckhpd %ymm5, %ymm4, %ymm7           /* s = [p1,q1,p3,q3]    */
        vaddsubpd %ymm7, %ymm6, %ymm3           /* t = b*w (complex)    */
        vaddpd  %ymm3, %ymm2, %ymm0             /* a + t                */
        vsubpd  %ymm3, %ymm2, %ymm1             /* a - t                */
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        addq    %r9, %rdx               /* next two twiddles            */
        decq    %rcx
        jnz     .Lj
        addq    %rbp, %rsi              /* rsi held base+16h, so now    */
                                        /* it is base+32h = next block  */
        decq    %r10
        jnz     .Lblock
        addq    %r14, %r14              /* h *= 2                       */
        shrq    $1, %rbx                /* stride /= 2                  */
        jmp     .Lstage

        /* ---- n = 1 : simple copy ----------------------------------- */
.Ln1:
        vmovupd (%rdx), %xmm0           /* x[0] = re, im                */
        vmovupd %xmm0, (%rcx)           /* y[0]                         */
        jmp     .Lret

        /* ---- n = 2 : y0 = x0+x1, y1 = x0-x1 ------------------------ */
.Ln2:
        vmovupd (%rdx), %xmm0           /* u = x0                       */
        vmovupd 16(%rdx), %xmm1         /* v = x1                       */
        movapd  %xmm0, %xmm2
        vaddpd  %xmm1, %xmm0, %xmm0
        vsubpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm0, (%rcx)
        vmovupd %xmm2, 16(%rcx)

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   fft, .-fft

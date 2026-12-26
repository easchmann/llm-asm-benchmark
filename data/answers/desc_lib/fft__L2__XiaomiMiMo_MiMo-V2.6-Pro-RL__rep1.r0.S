/*
 *  void fft(long n, const double *tw, const double *x, double *y)
 *
 *  Iterative radix-2 Cooley-Tukey (decimation in time):
 *    1) copy x into y in bit-reversed order,
 *    2) butterflies for half block sizes s = 1, 2, 4, ..., n/2.
 *
 *  Complex numbers are interleaved: index 2*j = real, 2*j+1 = imag.
 *  Element j lives at byte offset 16*j of a double array.
 *
 *  Args (SysV):  rdi = n,  rsi = tw,  rdx = x,  rcx = y
 *  Register usage in the code below:
 *    r15 = n            r12 = y            r13 = tw
 */

        .text
        .p2align 4
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* n  */
        movq    %rsi, %r13              /* tw */
        movq    %rdx, %r14              /* x  */
        movq    %rcx, %r12              /* y  */

        /* ---------------- n == 1: trivial ---------------- */
        cmpq    $1, %r15
        jne     .Lbrev
        vmovupd (%r14), %xmm0
        vmovupd %xmm0, (%r12)
        jmp     .Ldone

/* --------- bit reversed copy:  y[brev(i)] = x[i] ---------- */
.Lbrev:
        xorl    %ebx, %ebx              /* i   = 0            */
        xorl    %r8d, %r8d              /* rev = brev(0) = 0  */
.Lbrev_loop:
        vmovupd (%r14), %xmm0           /* x[i]  (re, im)     */
        movq    %r8, %rax
        shlq    $4, %rax                /* 16 * brev(i)       */
        vmovupd %xmm0, (%r12, %rax)     /* y[brev(i)]         */
        addq    $16, %r14               /* next x element     */
        addq    $1, %rbx
        cmpq    %r15, %rbx
        jge     .Lside1

        /* produce brev(i+1) from brev(i): clear leading ones,
           then flip the first zero (Counter/reversal trick)   */
        movq    %r15, %rax
        shrq    $1, %rax                /* bit = n >> 1       */
.Lbr_upd:
        testq   %r8, %rax
        jz      .Lbr_fin
        xorq    %rax, %r8
        shrq    $1, %rax
        jmp     .Lbr_upd
.Lbr_fin:
        xorq    %rax, %r8
        jmp     .Lbrev_loop

/* ---------------- stage s = 1 (no twiddles) ---------------- */
.Lside1:
        movq    %r12, %r14              /* pointer into y     */
        movq    %r15, %rbx
        shrq    $1, %rbx                /* n/2 butterflies    */
.Lside1_loop:
        vmovupd (%r14), %xmm0           /* a                  */
        vmovupd 16(%r14), %xmm1         /* b                  */
        vaddpd  %xmm1, %xmm0, %xmm2     /* a + b              */
        vsubpd  %xmm1, %xmm0, %xmm3     /* a - b              */
        vmovupd %xmm2, (%r14)
        vmovupd %xmm3, 16(%r14)
        addq    $32, %r14
        decq    %rbx
        jnz     .Lside1_loop

/* -------- stages s = 2, 4, ..., n/2 (twiddles used) -------- */
        /* ymm12 = [-0.0, +0.0, -0.0, +0.0] sign mask           */
        vmovupd .Lsignmask(%rip), %ymm12

        movq    %r15, %r8
        shrq    $2, %r8                 /* nBlocks = n/4 (s=2) */
        jz      .Ldone
        movq    %r8, %rbx               /* rbx = nBlocks       */
        movq    $1, %r11                /* r11 = s/2 = 1       */
        movq    $32, %r10               /* r10 = 16*s = 32     */
        movq    $64, %rdx               /* rdx = 32*s = 64     */
        movq    %r15, %r14
        shlq    $2, %r14                /* r14 = 16*step = 4*n */

.Lstage:
        movq    %r12, %rdi              /* block pointer       */
        movq    %rbx, %r8               /* block counter       */
.Lblock:
        movq    %rdi, %rsi              /* ptrA  (k .. k+s-1)  */
        leaq    (%rdi, %r10), %rax      /* ptrB  (k+s .. k+2s) */
        movq    %r13, %rcx              /* ptrTw               */
        movq    %r11, %r9               /* inner counter       */
.Lk:
        vmovupd (%rsi), %ymm0           /* A = a(k), a(k+1)    */
        vmovupd (%rax), %ymm1           /* B = b(k), b(k+1)    */

        vmovupd (%rcx), %xmm2           /* tw[k*step]          */
        vmovupd (%rcx, %r14), %xmm3     /* tw[(k+1)*step]      */
        vinsertf128 $1, %xmm3, %ymm2, %ymm4      /* W         */

        vpermilpd $0, %ymm4, %ymm5      /* wr,wr,wr,wr         */
        vpermilpd $15, %ymm4, %ymm6     /* wi,wi,wi,wi         */
        vmulpd  %ymm1, %ymm5, %ymm7     /* br*wr, bi*wr        */
        vmulpd  %ymm1, %ymm6, %ymm8     /* br*wi, bi*wi        */
        vpermilpd $5, %ymm8, %ymm8      /* bi*wi, br*wi        */
        vxorpd  %ymm12, %ymm8, %ymm8    /* -bi*wi, br*wi       */
        vaddpd  %ymm8, %ymm7, %ymm8     /* T = B * W           */

        vaddpd  %ymm8, %ymm0, %ymm7     /* a + T               */
        vsubpd  %ymm8, %ymm0, %ymm9     /* a - T               */
        vmovupd %ymm7, (%rsi)
        vmovupd %ymm9, (%rax)

        addq    $32, %rsi
        addq    $32, %rax
        leaq    (%rcx, %r14, 2), %rcx   /* advance 2 twiddles  */
        decq    %r9
        jnz     .Lk

        addq    %rdx, %rdi              /* next block          */
        decq    %r8
        jnz     .Lblock

        /* advance to the next stage                            */
        shrq    $1, %rbx                /* nBlocks /= 2        */
        jz      .Ldone
        addq    %r11, %r11              /* s/2  *= 2           */
        addq    %r10, %r10              /* 16*s *= 2           */
        addq    %rdx, %rdx              /* 32*s *= 2           */
        shrq    $1, %r14                /* 16*step /= 2        */
        jmp     .Lstage

/* ---------------- formailities ---------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft

        .section .rodata
        .align 32
.Lsignmask:
        .quad   0x8000000000000000
        .quad   0
        .quad   0x8000000000000000
        .quad   0

        .section .note.GNU-stack,"",@progbits

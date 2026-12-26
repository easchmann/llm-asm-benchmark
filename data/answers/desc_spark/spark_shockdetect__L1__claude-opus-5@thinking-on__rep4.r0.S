/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 * cell i fields: rho=+0, u=+8, v=+16, w=+24, p=+32, gamma=+40, e=+48
 * cell i base   : q + 56*(i+1)
 * call-id: 904873
 */
        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* stack scratch layout (relative to the 32-byte aligned rsp):
 *      0    .. 575   : pbuf[72]
 *      576  .. 1151  : cbuf[72]
 *      1152 .. 1727  : ubuf[72]
 * only 66 entries of each are ever touched (block of 64 + 2 halo cells)
 */
#define PBUF    0
#define CBUF    576
#define UBUF    1152
#define BLK     64

spark_shockdetect:
        push    %rbp
        mov     %rsp, %rbp
        and     $-32, %rsp
        sub     $1792, %rsp

        test    %rdi, %rdi
        jle     .Ldone                  /* n >= 1 per contract, be safe */

        vbroadcastsd %xmm0, %ymm15              /* tiny      */
        vbroadcastsd .Lhalf(%rip), %ymm14       /* 0.5       */
        vbroadcastsd .Ltenth(%rip), %ymm13      /* 0.1       */
        vbroadcastsd .Labsmask(%rip), %ymm12    /* 7fff..ff  */
        vbroadcastsd .Lsignmask(%rip), %ymm11   /* 8000..00  */

        xor     %r8d, %r8d              /* i0 = 0 */

/* ======================= block loop ======================= */
.Lblock:
        mov     %rdi, %r9
        sub     %r8, %r9                /* remaining = n - i0 */
        cmp     $BLK, %r9
        jle     .Lhave_len
        mov     $BLK, %r9               /* L = min(remaining, 64) */
.Lhave_len:

/* ---- pass 1: build p[], c[], u[] for cells i0-1 .. i0+L ---- */
        imul    $56, %r8, %rax
        add     %rsi, %rax              /* &cell(i0-1) = q + 56*i0 */
        xor     %r11d, %r11d            /* k = 0 */
        lea     2(%r9), %rcx            /* count = L + 2 */

.Lfill4:
        cmp     $4, %rcx
        jl      .Lfill1

        /* rho (offset 0) of 4 consecutive cells */
        vmovsd  0(%rax), %xmm0
        vmovhpd 56(%rax), %xmm0, %xmm0
        vmovsd  112(%rax), %xmm1
        vmovhpd 168(%rax), %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm0, %ymm0
        /* p (offset 32) */
        vmovsd  32(%rax), %xmm1
        vmovhpd 88(%rax), %xmm1, %xmm1
        vmovsd  144(%rax), %xmm2
        vmovhpd 200(%rax), %xmm2, %xmm2
        vinsertf128 $1, %xmm2, %ymm1, %ymm1
        /* gamma (offset 40) */
        vmovsd  40(%rax), %xmm2
        vmovhpd 96(%rax), %xmm2, %xmm2
        vmovsd  152(%rax), %xmm3
        vmovhpd 208(%rax), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm2, %ymm2
        /* u (offset 8) */
        vmovsd  8(%rax), %xmm3
        vmovhpd 64(%rax), %xmm3, %xmm3
        vmovsd  120(%rax), %xmm4
        vmovhpd 176(%rax), %xmm4, %xmm4
        vinsertf128 $1, %xmm4, %ymm3, %ymm3

        vmaxpd  %ymm15, %ymm0, %ymm0    /* max(rho, tiny)        */
        vmulpd  %ymm1, %ymm2, %ymm2     /* gamma * p             */
        vdivpd  %ymm0, %ymm2, %ymm2     /* / max(rho,tiny)       */
        vsqrtpd %ymm2, %ymm2            /* c                     */

        vmovupd %ymm1, PBUF(%rsp,%r11,8)
        vmovupd %ymm2, CBUF(%rsp,%r11,8)
        vmovupd %ymm3, UBUF(%rsp,%r11,8)

        add     $4, %r11
        add     $224, %rax
        sub     $4, %rcx
        jmp     .Lfill4

.Lfill1:
        test    %rcx, %rcx
        jle     .Lfill_done
.Lfill1_loop:
        vmovsd  0(%rax), %xmm0          /* rho   */
        vmovsd  32(%rax), %xmm1         /* p     */
        vmovsd  40(%rax), %xmm2         /* gamma */
        vmovsd  8(%rax), %xmm3          /* u     */
        vmaxsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm1, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2
        vmovsd  %xmm1, PBUF(%rsp,%r11,8)
        vmovsd  %xmm2, CBUF(%rsp,%r11,8)
        vmovsd  %xmm3, UBUF(%rsp,%r11,8)
        inc     %r11
        add     $56, %rax
        dec     %rcx
        jg      .Lfill1_loop
.Lfill_done:

/* ---- pass 2: flags for cells i0 .. i0+L-1 ----
 * buffer index of cell i0+t is t+1, so the neighbourhood of t is
 * buf[t] (i-1), buf[t+1] (i), buf[t+2] (i+1)
 */
        lea     (%rdx,%r8,8), %r10      /* &shock[i0] */
        xor     %r11d, %r11d            /* t = 0 */
        mov     %r9, %rcx               /* L */

.Lmain4:
        cmp     $4, %rcx
        jl      .Lmain1

        vmovupd PBUF+0(%rsp,%r11,8), %ymm0      /* p[i-1] */
        vmovupd PBUF+8(%rsp,%r11,8), %ymm1      /* p[i]   */
        vmovupd PBUF+16(%rsp,%r11,8), %ymm2     /* p[i+1] */
        vminpd  %ymm1, %ymm0, %ymm3
        vminpd  %ymm2, %ymm3, %ymm3             /* pmin */
        vsubpd  %ymm0, %ymm2, %ymm4             /* p[i+1]-p[i-1] */
        vmulpd  %ymm14, %ymm4, %ymm4
        vandpd  %ymm12, %ymm4, %ymm4            /* grad */
        vmulpd  %ymm14, %ymm3, %ymm3            /* 0.5*pmin */
        vcmppd  $0x0d, %ymm3, %ymm4, %ymm4      /* grad >= 0.5*pmin */

        vmovupd CBUF+0(%rsp,%r11,8), %ymm0
        vmovupd CBUF+8(%rsp,%r11,8), %ymm1
        vmovupd CBUF+16(%rsp,%r11,8), %ymm2
        vminpd  %ymm1, %ymm0, %ymm0
        vminpd  %ymm2, %ymm0, %ymm0             /* cmin */
        vmulpd  %ymm13, %ymm0, %ymm0            /* 0.1*cmin */
        vxorpd  %ymm11, %ymm0, %ymm0            /* -(0.1*cmin) */

        vmovupd UBUF+0(%rsp,%r11,8), %ymm1      /* u[i-1] */
        vmovupd UBUF+16(%rsp,%r11,8), %ymm2     /* u[i+1] */
        vsubpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2            /* div */
        vcmppd  $0x0d, %ymm2, %ymm0, %ymm0      /* -(0.1*cmin) >= div */

        vandpd  %ymm0, %ymm4, %ymm0
        vpsrlq  $63, %ymm0, %ymm0               /* mask -> 0/1 */
        vmovdqu %ymm0, (%r10)

        add     $4, %r11
        add     $32, %r10
        sub     $4, %rcx
        jmp     .Lmain4

.Lmain1:
        test    %rcx, %rcx
        jle     .Lblock_done
.Lmain1_loop:
        vmovsd  PBUF+0(%rsp,%r11,8), %xmm0
        vmovsd  PBUF+8(%rsp,%r11,8), %xmm1
        vmovsd  PBUF+16(%rsp,%r11,8), %xmm2
        vminsd  %xmm1, %xmm0, %xmm3
        vminsd  %xmm2, %xmm3, %xmm3             /* pmin */
        vsubsd  %xmm0, %xmm2, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vandpd  %xmm12, %xmm4, %xmm4            /* grad */
        vmulsd  %xmm14, %xmm3, %xmm3            /* 0.5*pmin */
        xor     %eax, %eax
        vcomisd %xmm3, %xmm4
        setae   %al                             /* grad >= 0.5*pmin */

        vmovsd  CBUF+0(%rsp,%r11,8), %xmm0
        vmovsd  CBUF+8(%rsp,%r11,8), %xmm1
        vmovsd  CBUF+16(%rsp,%r11,8), %xmm2
        vminsd  %xmm1, %xmm0, %xmm0
        vminsd  %xmm2, %xmm0, %xmm0             /* cmin */
        vmulsd  %xmm13, %xmm0, %xmm0
        vxorpd  %xmm11, %xmm0, %xmm0            /* -(0.1*cmin) */
        vmovsd  UBUF+0(%rsp,%r11,8), %xmm1
        vmovsd  UBUF+16(%rsp,%r11,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2            /* div */
        xor     %r9d, %r9d
        vcomisd %xmm2, %xmm0
        setae   %r9b                            /* -(0.1*cmin) >= div */

        and     %r9b, %al
        movzbl  %al, %eax
        mov     %rax, (%r10)

        inc     %r11
        add     $8, %r10
        dec     %rcx
        jg      .Lmain1_loop

.Lblock_done:
        add     %r11, %r8               /* i0 += L (r11 == L here) */
        cmp     %rdi, %r8
        jl      .Lblock

.Ldone:
        vzeroupper
        mov     %rbp, %rsp
        pop     %rbp
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata.cst8,"aM",@progbits,8
        .align  8
.Lhalf:         .quad   0x3fe0000000000000      /* 0.5 */
.Ltenth:        .quad   0x3fb999999999999a      /* 0.1 */
.Labsmask:      .quad   0x7fffffffffffffff
.Lsignmask:     .quad   0x8000000000000000
        .section .note.GNU-stack,"",@progbits

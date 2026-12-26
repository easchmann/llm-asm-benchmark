# ---------------------------------------------------------------------------
# void spark_flattening(long n, const double *q, double *flat)
#
# Cell k occupies q[7*(k+3) .. 7*(k+3)+6]:
#   rho=0, u=1, v=2, w=3, p=4, gamma=5, e=6
# Byte address of field f of cell k is  q + 56*k + 168 + 8*f.
#
# For every output cell i (0 <= i < n):
#   m = 1
#   for j = i-1, i, i+1:
#       d1 = |p[j+1] - p[j-1]|
#       d2 = |p[j+2] - p[j-2]|
#       beta = d1 / max(d2, 1e-99)
#       z = d1 / (gamma[j] * p[j])
#       f = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
#       if u[j+1] < u[j-1]:
#           f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
#       else:
#           f = 1
#       m = min(m, f)
#   flat[i] = m
#
# Register setup during the main loop:
#   r8 = q + 56*i (base byte address of cell i)
#   rcx = iteration counter, rdx = cursor into flat[]
#   xmm5 = running minimum m
#   callee-saved constants (saved/restored on the stack):
#     xmm10 = 0.85-0.75, xmm11 = 0.75-0.25, xmm12 = |x| mask,
#     xmm13 = 1.0, xmm14 = 0.85, xmm15 = 0.75
#
# For j = i-1+t with off = 56*t, offsets relative to r8 are:
#   p[j-2] = off+32    p[j-1] = off+88    p[j] = off+144
#   p[j+1] = off+200   p[j+2] = off+256   gamma[j] = off+152
#   u[j-1] = off+64    u[j+1] = off+176
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function

        .macro SBODY off
        vmovsd    \off+200(%r8), %xmm3          /* p[j+1] */
        vsubsd    \off+88(%r8), %xmm3, %xmm3    /* - p[j-1] */
        vandpd    %xmm12, %xmm3, %xmm3          /* d1 = |...| */
        vmovsd    \off+256(%r8), %xmm1          /* p[j+2] */
        vsubsd    \off+32(%r8), %xmm1, %xmm1    /* - p[j-2] */
        vandpd    %xmm12, %xmm1, %xmm1          /* |...| */
        vmaxsd    CEPS(%rip), %xmm1, %xmm1      /* max(d2, 1e-99) */
        vdivsd    %xmm1, %xmm3, %xmm2           /* beta = d1 / denom */
        vsubsd    %xmm2, %xmm14, %xmm2          /* 0.85 - beta */
        vdivsd    %xmm10, %xmm2, %xmm2          /* / (0.85 - 0.75) */
        vminsd    %xmm13, %xmm2, %xmm2          /* min(1, ...) */
        vmaxsd    CZERO(%rip), %xmm2, %xmm2     /* max(0, ...) -> f */
        vmovsd    \off+152(%r8), %xmm6          /* gamma[j] */
        vmulsd    \off+144(%r8), %xmm6, %xmm6   /* gamma[j] * p[j] */
        vdivsd    %xmm6, %xmm3, %xmm7           /* z = d1 / denom */
        vsubsd    %xmm7, %xmm15, %xmm7          /* 0.75 - z */
        vdivsd    %xmm11, %xmm7, %xmm7          /* / (0.75 - 0.25) */
        vminsd    %xmm13, %xmm7, %xmm7          /* min(1, ...) */
        vmaxsd    %xmm7, %xmm2, %xmm2           /* then-value = max(f, clamp) */
        vmovsd    \off+176(%r8), %xmm1          /* u[j+1] */
        vmovsd    \off+64(%r8), %xmm4           /* u[j-1] */
        vcmpltpd  %xmm4, %xmm1, %xmm1           /* mask: u[j+1] < u[j-1] */
        vandpd    %xmm1, %xmm2, %xmm2           /* mask & then-value */
        vandnpd   %xmm13, %xmm1, %xmm6          /* ~mask & 1.0 */
        vorpd     %xmm2, %xmm6, %xmm6           /* select(bitwise) */
        vminsd    %xmm6, %xmm5, %xmm5           /* m = min(m, f) */
        .endm

spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */

        /* save callee-saved xmm10-xmm15 (no calls are made) */
        sub       $96, %rsp
        vmovupd   %xmm10, 0(%rsp)
        vmovupd   %xmm11, 16(%rsp)
        vmovupd   %xmm12, 32(%rsp)
        vmovupd   %xmm13, 48(%rsp)
        vmovupd   %xmm14, 64(%rsp)
        vmovupd   %xmm15, 80(%rsp)

        /* constants */
        vmovsd    C085(%rip), %xmm14            /* 0.85 */
        vmovsd    C075(%rip), %xmm15            /* 0.75 */
        vsubsd    %xmm15, %xmm14, %xmm10        /* 0.85 - 0.75 */
        vsubsd    C025(%rip), %xmm15, %xmm11    /* 0.75 - 0.25 */
        vmovsd    ABSMASK(%rip), %xmm12         /* |x| mask */
        vmovsd    CONE(%rip), %xmm13            /* 1.0 */

        mov       %rdi, %rcx                    /* n */
        mov       %rsi, %r8                     /* q + 56*i, starting i = 0 */
.Lloop:
        vmovapd   %xmm13, %xmm5                 /* m <- 1 */
        SBODY     0                             /* j = i-1 */
        SBODY     56                            /* j = i   */
        SBODY     112                           /* j = i+1 */
        vmovsd    %xmm5, (%rdx)                 /* flat[i] = m */
        add       $8, %rdx
        add       $56, %r8                      /* advance to next i */
        dec       %rcx
        jnz       .Lloop

        vmovupd   0(%rsp), %xmm10
        vmovupd   16(%rsp), %xmm11
        vmovupd   32(%rsp), %xmm12
        vmovupd   48(%rsp), %xmm13
        vmovupd   64(%rsp), %xmm14
        vmovupd   80(%rsp), %xmm15
        add       $96, %rsp
        ret
.Lend:
        .size   spark_flattening, .Lend-spark_flattening

        .section .rodata
        .balign 8
ABSMASK:    .quad 0x7fffffffffffffff
C085:       .double 0.85
C075:       .double 0.75
C025:       .double 0.25
CONE:       .double 1.0
CZERO:      .double 0.0
CEPS:       .double 1e-99

        .section .note.GNU-stack,"",@progbits

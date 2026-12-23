/*
 *  void ni_flattening(long n, const double *q, double *flat)
 *
 *  q    : n+4 cells, numbered -2 .. n+1, 7 doubles per cell:
 *           0 rho, 1 ux, 2 uy, 3 uz, 4 p, 5 gamma, 6 e
 *         element v of cell j lives at q[7*(j+2)+v].
 *  flat : n outputs, flat[i] for cell 0 <= i < n (write only).
 *
 *  dp  = |p[i+1] - p[i-1]|
 *  b   = dp / max(1e-99, |p[i+2] - p[i-2]|)
 *  Z   = dp / (gamma[i] * p[i])
 *  a   = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *  g   = min(1, (0.75 - Z) / (0.75 - 0.25))
 *  flat[i] = (u[i+1] < u[i]) ? max(a, g) : 1.0
 *
 *  x86-64, System V ABI, GNU assembler (AT&T).  AVX 256 bit main loop.
 */

        .text

        .globl  ni_flattening
        .type   ni_flattening, @function

/*
 * Gather one field (density, ux, ... ) of 4 consecutive cells into a ymm
 * register.  The four values sit 56 bytes apart starting at \o0(%r8).
 *   \dy = [ M[\o0], M[\o1], M[\o2], M[\o3] ]     (\dx is the xmm form of \dy)
 * Scratch: %xmm6, %xmm7.
 */
        .macro  GATHER4 dy, dx, o0, o1, o2, o3
        vmovsd          \o0(%r8), %xmm6
        vmovsd          \o1(%r8), %xmm7
        vunpcklpd       %xmm7, %xmm6, \dx
        vmovsd          \o2(%r8), %xmm6
        vmovsd          \o3(%r8), %xmm7
        vunpcklpd       %xmm7, %xmm6, %xmm6
        vinsertf128     $1, %xmm6, \dy, \dy
        .endm

ni_flattening:
        /* rdi = n, rsi = q, rdx = flat                                     */
        testq   %rdi, %rdi
        jle     .Lret

        movq    %rdi, %r10
        andq    $3, %r10                /* tail = n & 3                      */
        shrq    $2, %rdi                /* blocks = n >> 2 (4 cells each)    */

        leaq    112(%rsi), %r8          /* r8 = q + 56*(i+2), i = current    */

        /* ---- constants (broadcast to all 4 lanes) ---------------------- */
        vbroadcastsd .LC_abs(%rip), %ymm8    /* abs() mask                  */
        vbroadcastsd .LC_eta(%rip), %ymm9    /* 1e-99                       */
        vbroadcastsd .LC_085(%rip), %ymm10   /* 0.85                        */
        vbroadcastsd .LC_100(%rip), %ymm11   /* 1.0                         */
        vbroadcastsd .LC_075(%rip), %ymm13   /* 0.75                        */
        vbroadcastsd .LC_050(%rip), %ymm14   /* 0.75 - 0.25 = 0.5           */
        vxorpd  %ymm15, %ymm15, %ymm15       /* 0.0                         */
        vsubpd  %ymm13, %ymm10, %ymm12       /* 0.85 - 0.75 (as in C)       */

        testq   %rdi, %rdi
        je      .Ltail

        .p2align 4
.Lvec:
        /* ---- b : |p[i+2]-p[i-2]| ------------------------------------- */
        GATHER4 %ymm0, %xmm0, -80, -24,  32,  88      /* p[i-2]            */
        GATHER4 %ymm1, %xmm1, 144, 200, 256, 312      /* p[i+2]            */
        vsubpd  %ymm0, %ymm1, %ymm1          /* p[i+2] - p[i-2]            */
        vandpd  %ymm8, %ymm1, %ymm1          /* dd                          */
        vmaxpd  %ymm9, %ymm1, %ymm1          /* den = max(eta, dd)          */

        /* ---- dp = |p[i+1]-p[i-1]| ------------------------------------ */
        GATHER4 %ymm2, %xmm2, -24,  32,  88, 144      /* p[i-1]            */
        GATHER4 %ymm3, %xmm3,  88, 144, 200, 256      /* p[i+1]            */
        vsubpd  %ymm2, %ymm3, %ymm3          /* p[i+1] - p[i-1]            */
        vandpd  %ymm8, %ymm3, %ymm3          /* dp                          */

        vdivpd  %ymm1, %ymm3, %ymm4          /* b = dp / den                */
        vsubpd  %ymm4, %ymm10, %ymm4         /* 0.85 - b                    */
        vdivpd  %ymm12, %ymm4, %ymm4         /* (0.85-b) / (0.85-0.75)      */
        vminpd  %ymm11, %ymm4, %ymm4         /* min(1, .)                   */
        vmaxpd  %ymm15, %ymm4, %ymm4         /* a = max(0, min(1, .))       */

        /* ---- Z = dp / (gamma*p),  g ---------------------------------- */
        GATHER4 %ymm0, %xmm0,  32,  88, 144, 200      /* p[i]              */
        GATHER4 %ymm1, %xmm1,  40,  96, 152, 208      /* gamma[i]          */
        vmulpd  %ymm0, %ymm1, %ymm1          /* gamma * p                   */
        vdivpd  %ymm1, %ymm3, %ymm1          /* Z = dp / (gamma*p)          */
        vsubpd  %ymm1, %ymm13, %ymm2         /* 0.75 - Z                    */
        vdivpd  %ymm14, %ymm2, %ymm2         /* (0.75 - Z) / 0.5            */
        vminpd  %ymm11, %ymm2, %ymm2         /* g = min(1, .)               */
        vmaxpd  %ymm2, %ymm4, %ymm4          /* h = max(a, g)               */

        /* ---- final selection using u[i+1] vs u[i] -------------------- */
        GATHER4 %ymm0, %xmm0,   8,  64, 120, 176      /* u[i]              */
        GATHER4 %ymm1, %xmm1,  64, 120, 176, 232      /* u[i+1]            */
        vcmppd  $1, %ymm0, %ymm1, %ymm5      /* mask = (u[i+1] < u[i])      */
        vandpd  %ymm5, %ymm4, %ymm2          /* mask  & h                   */
        vandnpd %ymm11, %ymm5, %ymm6         /* ~mask & 1.0                 */
        vorpd   %ymm6, %ymm2, %ymm2          /* result                      */
        vmovupd %ymm2, (%rdx)                /* flat[i .. i+3]              */

        addq    $224, %r8                    /* 4 cells * 56 bytes          */
        addq    $32, %rdx                    /* 4 doubles                   */
        decq    %rdi
        jnz     .Lvec

        /* ---- scalar tail --------------------------------------------- */
.Ltail:
        testq   %r10, %r10
        je      .Lret

        .p2align 4
.Lscalar:
        vmovsd  -24(%r8), %xmm0              /* p[i-1]                      */
        vmovsd   88(%r8), %xmm1              /* p[i+1]                      */
        vsubsd  %xmm0, %xmm1, %xmm1
        vandpd  %xmm8, %xmm1, %xmm1          /* dp                          */

        vmovsd  -80(%r8), %xmm0              /* p[i-2]                      */
        vmovsd  144(%r8), %xmm2              /* p[i+2]                      */
        vsubsd  %xmm0, %xmm2, %xmm2
        vandpd  %xmm8, %xmm2, %xmm2          /* dd                          */
        vmaxsd  %xmm9, %xmm2, %xmm2          /* den = max(eta, dd)          */
        vdivsd  %xmm2, %xmm1, %xmm3          /* b                           */

        vsubsd  %xmm3, %xmm10, %xmm3
        vdivsd  %xmm12, %xmm3, %xmm3
        vminsd  %xmm11, %xmm3, %xmm3
        vmaxsd  %xmm15, %xmm3, %xmm3         /* a                           */

        vmovsd   32(%r8), %xmm4              /* p[i]                        */
        vmulsd   40(%r8), %xmm4, %xmm4       /* gamma * p                   */
        vdivsd   %xmm4, %xmm1, %xmm4         /* Z                           */
        vsubsd   %xmm4, %xmm13, %xmm5
        vdivsd   %xmm14, %xmm5, %xmm5
        vminsd   %xmm11, %xmm5, %xmm5        /* g                           */
        vmaxsd   %xmm5, %xmm3, %xmm0         /* h = max(a, g)               */

        vmovsd   64(%r8), %xmm5              /* u[i+1]                      */
        comisd    8(%r8), %xmm5              /* flags: u[i+1] ? u[i]        */
        jb      .Lkeep                       /* u[i+1] < u[i] -> keep h     */
        vmovsd  .LC_100(%rip), %xmm0         /* otherwise 1.0               */
.Lkeep:
        vmovsd  %xmm0, (%rdx)

        addq    $56, %r8
        addq    $8, %rdx
        decq    %r10
        jnz     .Lscalar

.Lret:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.LC_abs:
        .quad   0x7fffffffffffffff
.LC_eta:
        .double 1e-99
.LC_085:
        .double 0.85
.LC_100:
        .double 1.0
.LC_075:
        .double 0.75
.LC_050:
        .double 0.5

        .section .note.GNU-stack,"",@progbits

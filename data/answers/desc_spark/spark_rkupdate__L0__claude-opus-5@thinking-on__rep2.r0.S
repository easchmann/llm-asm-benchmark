/* spark_rkupdate: Runge-Kutta conservative update, x86-64 AVX2, SysV ABI
 *
 * rdi = n, rsi = s0, rdx = s, rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 */

        .section .rodata
        .align 8
.LC_half:
        .quad   0x3fe0000000000000      /* 0.5 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        /* r = dt / dx, broadcast the loop-invariant scalars */
        vdivsd  %xmm1, %xmm0, %xmm7         /* r            */
        vbroadcastsd %xmm7,  %ymm11         /* ymm11 = r    */
        vbroadcastsd %xmm2,  %ymm8          /* ymm8  = c1   */
        vbroadcastsd %xmm3,  %ymm9          /* ymm9  = c2   */
        vbroadcastsd %xmm4,  %ymm10         /* ymm10 = c3   */
        vmovsd  .LC_half(%rip), %xmm7       /* xmm7  = 0.5  */
        /* xmm5 = smalldens, xmm6 = smalle stay live */

        .align 16
.Lloop:
        /* ---- u0[0..3] = { a0, a0*a1, a0*a2, a0*a3 }, u0[4] = a0*a4 ---- */
        vbroadcastsd (%rsi), %ymm0          /* a[DENS] in all lanes      */
        vmovupd (%rsi), %ymm1               /* { a0, a1, a2, a3 }        */
        vmulpd  %ymm0, %ymm1, %ymm1
        vblendpd $1, %ymm0, %ymm1, %ymm1    /* lane0 <- a0               */
        vmulsd  32(%rsi), %xmm0, %xmm12     /* u0[4] = a0 * a[ENER]      */

        /* ---- us[0..3] = { b0, b0*b1, b0*b2, b0*b3 }, us[4] = b0*b4 ---- */
        vbroadcastsd (%rdx), %ymm2          /* b[DENS] in all lanes      */
        vmovupd (%rdx), %ymm3               /* { b0, b1, b2, b3 }        */
        vmulpd  %ymm2, %ymm3, %ymm3
        vblendpd $1, %ymm2, %ymm3, %ymm3    /* lane0 <- b0               */
        vmulsd  32(%rdx), %xmm2, %xmm13     /* us[4] = b0 * b[ENER]      */

        /* ---- t[v] = r * (fl[v] - fr[v])  == -(r*(fr[v]-fl[v])) ---- */
        vmovupd (%rcx), %ymm4               /* fl[0..3]                  */
        vsubpd  40(%rcx), %ymm4, %ymm4      /* fl - fr                   */
        vmulpd  %ymm11, %ymm4, %ymm4
        vmovsd  32(%rcx), %xmm14            /* fl[4]                     */
        vsubsd  72(%rcx), %xmm14, %xmm14    /* fl[4] - fr[4]             */
        vmulsd  %xmm11, %xmm14, %xmm14

        /* ---- u[v] = (c1*u0[v] + c2*us[v]) + c3*t[v] ---- */
        vmulpd  %ymm8,  %ymm1,  %ymm1
        vmulpd  %ymm9,  %ymm3,  %ymm3
        vaddpd  %ymm3,  %ymm1,  %ymm1
        vmulpd  %ymm10, %ymm4,  %ymm4
        vaddpd  %ymm4,  %ymm1,  %ymm1       /* u[0..3]                   */

        vmulsd  %xmm8,  %xmm12, %xmm12
        vmulsd  %xmm9,  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm10, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm12, %xmm12      /* u[4]                      */

        /* ---- rho = (u[0] > smalldens) ? u[0] : smalldens ---- */
        vmaxsd  %xmm5, %xmm1, %xmm2         /* rho                       */
        vbroadcastsd %xmm2, %ymm3           /* rho in all lanes          */
        vdivpd  %ymm3, %ymm1, %ymm1         /* { -, vx, vy, vz }         */
        vblendpd $1, %ymm3, %ymm1, %ymm1    /* { rho, vx, vy, vz }       */
        vmovupd %ymm1, (%rdx)               /* store DENS,VELX,VELY,VELZ */

        /* ---- e = u[4]/rho ; e = (smalle > e) ? smalle : e ---- */
        vdivsd  %xmm2,  %xmm12, %xmm12
        vmaxsd  %xmm12, %xmm6,  %xmm12      /* e                         */
        vmovsd  %xmm12, 32(%rdx)            /* store ENER                */

        /* ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz) ---- */
        vextractf128 $1, %ymm1, %xmm4       /* { vy, vz }                */
        vunpckhpd %xmm1, %xmm1, %xmm3       /* vx                        */
        vmulsd  %xmm3, %xmm3, %xmm3         /* vx*vx                     */
        vmulsd  %xmm4, %xmm4, %xmm0         /* vy*vy                     */
        vaddsd  %xmm0, %xmm3, %xmm3
        vunpckhpd %xmm4, %xmm4, %xmm4       /* vz                        */
        vmulsd  %xmm4, %xmm4, %xmm4         /* vz*vz                     */
        vaddsd  %xmm4, %xmm3, %xmm3         /* sum                       */
        vmulsd  %xmm7, %xmm3, %xmm3         /* 0.5*sum                   */
        vsubsd  %xmm3, %xmm12, %xmm3        /* ei = e - 0.5*sum          */
        vmaxsd  %xmm3, %xmm6, %xmm3         /* (smalle > ei) ? smalle:ei */
        vmovsd  %xmm3, 40(%rdx)             /* store EINT                */

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jne     .Lloop

        vzeroupper
.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits

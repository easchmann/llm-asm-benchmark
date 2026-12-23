/* x86-64 AT&T syntax, SysV ABI, SSE2 implementation of spark_rkupdate */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_rkupdate
        .type spark_rkupdate,@function
spark_rkupdate:
        /* integer args:
             rdi = n
             rsi = s0
             rdx = s
             rcx = flux
           float args:
             xmm0 = dt
             xmm1 = dx
             xmm2 = c1
             xmm3 = c2
             xmm4 = c3
             xmm5 = smalldens
             xmm6 = smalle
        */

        /* keep constants in high xmm registers across the loop */
        movsd   %xmm2, %xmm8            /* c1 */
        movsd   %xmm3, %xmm9            /* c2 */
        movsd   %xmm5, %xmm11           /* smalldens */
        movsd   %xmm6, %xmm12           /* smalle */

        movsd   %xmm0, %xmm10
        divsd   %xmm1, %xmm10           /* xmm10 = dt/dx */
        mulsd   %xmm4, %xmm10           /* xmm10 = c3*(dt/dx) = coef */

        movsd   .Lhalf(%rip), %xmm13    /* 0.5 */

        test    %rdi, %rdi
        jle     .Lend

        mov     %rsi, %r8               /* s0 pointer, 48 bytes per cell */
        mov     %rdx, %r9               /* s pointer, 48 bytes per cell */
        mov     %rcx, %r10              /* flux pointer, face i, 40 bytes per face */

.Lloop:
        /* load s0 cell: rho0, vx0, vy0, vz0, E0 */
        movsd   (%r8), %xmm0            /* rho0 */
        movsd   8(%r8), %xmm1           /* vx0 */
        movsd   16(%r8), %xmm2          /* vy0 */
        movsd   24(%r8), %xmm3          /* vz0 */
        movsd   32(%r8), %xmm4          /* E0 */

        /* load s cell: rho, vx, vy, vz, E */
        movsd   (%r9), %xmm5            /* rho */
        movsd   8(%r9), %xmm6           /* vx */
        movsd   16(%r9), %xmm7          /* vy */
        movsd   24(%r9), %xmm14         /* vz */
        movsd   32(%r9), %xmm15         /* E */

        /* U0[1..4] = rho0 * (vx0,vy0,vz0,E0) ; U0[0] = rho0 (already in xmm0) */
        mulsd   %xmm0, %xmm1
        mulsd   %xmm0, %xmm2
        mulsd   %xmm0, %xmm3
        mulsd   %xmm0, %xmm4

        /* Us[1..4] = rho * (vx,vy,vz,E) ; Us[0] = rho (already in xmm5) */
        mulsd   %xmm5, %xmm6
        mulsd   %xmm5, %xmm7
        mulsd   %xmm5, %xmm14
        mulsd   %xmm5, %xmm15

        /* scale by c1 and c2 */
        mulsd   %xmm8, %xmm0
        mulsd   %xmm8, %xmm1
        mulsd   %xmm8, %xmm2
        mulsd   %xmm8, %xmm3
        mulsd   %xmm8, %xmm4

        mulsd   %xmm9, %xmm5
        mulsd   %xmm9, %xmm6
        mulsd   %xmm9, %xmm7
        mulsd   %xmm9, %xmm14
        mulsd   %xmm9, %xmm15

        /* W[k] = c1*U0[k] + c2*Us[k]  (flux term applied below) */
        addsd   %xmm5, %xmm0
        addsd   %xmm6, %xmm1
        addsd   %xmm7, %xmm2
        addsd   %xmm14, %xmm3
        addsd   %xmm15, %xmm4

        /* subtract coef * (flux[i+1][k] - flux[i][k]) for k = 0..4 */
        movsd   (%r10), %xmm5
        movsd   40(%r10), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        subsd   %xmm6, %xmm0

        movsd   8(%r10), %xmm5
        movsd   48(%r10), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        subsd   %xmm6, %xmm1

        movsd   16(%r10), %xmm5
        movsd   56(%r10), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        subsd   %xmm6, %xmm2

        movsd   24(%r10), %xmm5
        movsd   64(%r10), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        subsd   %xmm6, %xmm3

        movsd   32(%r10), %xmm5
        movsd   72(%r10), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   %xmm10, %xmm6
        subsd   %xmm6, %xmm4

        /* now xmm0..xmm4 = W0..W4 */

        maxsd   %xmm11, %xmm0           /* rho' = max(W0, smalldens) */

        divsd   %xmm0, %xmm1            /* vx' = W1 / rho' */
        divsd   %xmm0, %xmm2            /* vy' = W2 / rho' */
        divsd   %xmm0, %xmm3            /* vz' = W3 / rho' */
        divsd   %xmm0, %xmm4            /* W4 / rho' */
        maxsd   %xmm12, %xmm4           /* E'  = max(W4/rho', smalle) */

        /* 0.5 * (vx'^2 + vy'^2 + vz'^2) */
        movsd   %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm13, %xmm5

        movsd   %xmm4, %xmm6
        subsd   %xmm5, %xmm6
        maxsd   %xmm12, %xmm6           /* e' = max(E' - 0.5*v^2, smalle) */

        /* store result cell: rho', vx', vy', vz', E', e' */
        movsd   %xmm0, (%r9)
        movsd   %xmm1, 8(%r9)
        movsd   %xmm2, 16(%r9)
        movsd   %xmm3, 24(%r9)
        movsd   %xmm4, 32(%r9)
        movsd   %xmm6, 40(%r9)

        add     $48, %r8
        add     $48, %r9
        add     $40, %r10

        dec     %rdi
        jnz     .Lloop

.Lend:
        ret
        .size spark_rkupdate, .-spark_rkupdate

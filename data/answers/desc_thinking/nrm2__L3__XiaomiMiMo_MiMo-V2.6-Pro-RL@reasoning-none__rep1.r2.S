        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        pushq   %rbp
        movq    %rsp, %rbp

        xorpd   %xmm0, %xmm0   /* scale = 0 */
        xorpd   %xmm1, %xmm1   /* ssq  = 0 */

        movq    %rdi, %r8
        andq    $-8, %r8       /* r8 = n & ~7 */
        jz      .Lscalar

        /* build constants */
        movabs  $0x7fffffffffffffff, %rax
        movq    %rax, %xmm15
        vpbroadcastq %xmm15, %ymm15     /* abs mask */

        vmovsd  .Lone(%rip), %xmm14

.Lvloop:
        vmovupd (%rsi), %ymm2
        vpand   %ymm15, %ymm2, %ymm2    /* abs */
        vmulpd  %ymm2, %ymm2, %ymm3     /* squares */

        /* horizontal max of abs into xmm6 */
        vextractf128 $1, %ymm2, %xmm4
        vmaxpd  %xmm4, %xmm2, %xmm5
        vpermilpd $0x5, %xmm5, %xmm4
        vmaxpd  %xmm4, %xmm5, %xmm5
        movhlps %xmm5, %xmm4
        vmaxsd  %xmm4, %xmm5, %xmm6     /* xmm6 = m */

        /* horizontal sum of squares into xmm7 */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %ymm3, %xmm5
        vpermilpd $0x5, %xmm5, %xmm4
        vaddpd  %xmm4, %xmm5, %xmm5
        movhlps %xmm5, %xmm4
        addsd   %xmm4, %xmm5            /* xmm5 = s */

        /* now update scale/msg qq:
           xmm0 = scale, xmm1 = ssq, xmm6 = m, xmm5 = s
           if scale < m:
               ssq = 1 + ssq*(scale/m)^2;
               scale = m
           else:
               ssq += (m/scale)^2 * (s/m^2)   // (m==0 -> s==0 -> no-op)
         */
        ucomisd %xmm6, %xmm0        /* compare scale vs m */
        jb      .Lupdate            /* scale < m */

        /* scale >= m */
        je      .Leq                /* scale == m */
        /* scale > m */
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm6        /* m vs 0 */
        je      .Lvcont             /* m == 0 -> s == 0 -> nop */
        /* m > 0, scale > m > 0 */
        movapd  %xmm6, %xmm2        /* m */
        divsd   %xmm0, %xmm2        /* m/scale */
        mulsd   %xmm2, %xmm2        /* (m/scale)^2 */
        movapd  %xmm5, %xmm3        /* s */
        divsd   %xmm6, %xmm3        /* s/m */
        divsd   %xmm6, %xmm3        /* s/m^2 */
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm1
        jmp     .Lvcont

.Leq:   /* scale == m */
        /* ssq += s/m^2 */
        movapd  %xmm5, %xmm2
        mulsd   %xmm6, %xmm6        /* m^2  (m>0 unless both 0; if 0, s=0 too) */
        divsd   %xmm6, %xmm2        /* s/m^2 */
        addsd   %xmm2, %xmm1
        jmp     .Lvcont

.Lupdate:
        /* scale < m  (m > 0 if scale==0; if scale==0 and m==0 we wouldn't be here) */
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm0
        je      .Lzero              /* scale == 0 (first nonzero) */
        /* scale > 0 */
        movapd  %xmm0, %xmm2
        divsd   %xmm6, %xmm2        /* scale/m */
        mulsd   %xmm2, %xmm2        /* (scale/m)^2 */
        mulsd   %xmm2, %xmm1        /* ssq*(scale/m)^2 */
        addsd   %xmm14, %xmm1       /* +1 */
        movapd  %xmm6, %xmm0
        jmp     .Lvcont

.Lzero: /* scale == 0, m > 0 */
        movapd  %xmm6, %xmm0
        movapd  %xmm14, %xmm1
        jmp     .Lvcont

.Lvcont:
        addq    $8, %rsi
        subq    $8, %r8
        jnz     .Lvloop

.Lscalar:
        movq    %rdi, %r9
        andq    $7, %r9
        jz      .Lfinish

        movabs  $0x7fffffffffffffff, %rax
        movq    %rax, %xmm15        /* abs mask */
        vmovsd  .Lone(%rip), %xmm14

.Lsloop:
        movsd   (%rsi), %xmm2
        addq    $8, %rsi
        andpd   %xmm15, %xmm2       /* xmm2 = m = abs(x[i]) */

        ucomisd %xmm2, %xmm0        /* scale vs m */
        jb      .Ls_upd

        /* scale >= m */
        je      .Ls_eq
        /* scale > m */
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm2
        je      .Ls_cont            /* m == 0 */
        movapd  %xmm2, %xmm3
        divsd   %xmm0, %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        jmp     .Ls_cont

.Ls_eq: /* scale == m */
        addsd   %xmm14, %xmm1
        jmp     .Ls_cont

.Ls_upd:
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm0
        je      .Ls_zero
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3
        mulsd   %xmm3, %xmm3
        mulsd   %xmm3, %xmm1
        addsd   %xmm14, %xmm1
        movapd  %xmm2, %xmm0
        jmp     .Ls_cont

.Ls_zero:
        movapd  %xmm2, %xmm0
        movapd  %xmm14, %xmm1

.Ls_cont:
        decq    %r9
        jnz     .Lsloop

.Lfinish:
        sqrtsd  %xmm1, %xmm2
        mulsd   %xmm2, %xmm0

        popq    %rbp
        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align 8
.Lone:
        .double 1.0

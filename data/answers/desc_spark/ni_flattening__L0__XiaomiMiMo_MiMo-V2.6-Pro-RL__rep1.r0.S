/*
 * ni_flattening - x86-64 assembly (System V AMD64 ABI), SSE2 only, no calls.
 *
 * void ni_flattening(long n, const double *q, double *flat);
 *      rdi = n, rsi = q, rdx = flat
 *
 * q[]: primitive state of the n+4 cells -2 .. n+1, 7 doubles per cell,
 *      in the order  0:DENS 1:VELX 2:VELY 3:VELZ 4:PRES 5:GAMC 6:RHOE
 *      Q(i,v) = q[7*(i+2) + v] = q + 56*i + 112 + 8*v
 *
 * Let p (= %r8) be the address of Q(i, DENS), i.e. p = q + 112 + 56*i.
 * Then, with v = PRES(4), GAMC(5), VELX(1):
 *      Q(i-2,PRES) = p - 80      Q(i-1,PRES) = p - 24
 *      Q(i  ,PRES) = p + 32      Q(i+1,PRES) = p + 88
 *      Q(i+2,PRES) = p + 144     Q(i  ,GAMC) = p + 40
 *      Q(i  ,VELX) = p + 8       Q(i+1,VELX) = p + 64
 *
 * Note on SSE2 min/max:  MINSD dst,src -> dst = (dst < src) ? dst : src
 *                        MAXSD dst,src -> dst = (dst > src) ? dst : src
 * which are exactly the C ternaries used in the reference implementation.
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* constants */
        movupd  .LC_abs(%rip), %xmm8      /* sign-bit clear mask              */
        xorpd   %xmm9,  %xmm9             /* 0.0                              */
        movsd   .LC_1e99(%rip), %xmm10    /* 1.0e-99                          */
        movsd   .LC_085(%rip),  %xmm11    /* 0.85                             */
        movsd   .LC_010(%rip),  %xmm12    /* 0.10                             */
        movsd   .LC_one(%rip),  %xmm13    /* 1.0                              */
        movsd   .LC_075(%rip),  %xmm14    /* 0.75                             */
        movsd   .LC_050(%rip),  %xmm15    /* 0.50                             */

        leaq    112(%rsi), %r8            /* p -> cell 0                      */
        /* %rdi = remaining count, %rdx = flat                               */

.Lloop:
        /* dp = Q(i+1,PRES) - Q(i-1,PRES)                                    */
        movsd   88(%r8), %xmm0
        subsd   -24(%r8), %xmm0
        /* dp2 = Q(i+2,PRES) - Q(i-2,PRES)                                   */
        movsd   144(%r8), %xmm1
        subsd   -80(%r8), %xmm1

        /* dp = |dp| , dp2 = |dp2|                                           */
        andpd   %xmm8, %xmm0
        andpd   %xmm8, %xmm1

        /* denom = (dp2 > 1e-99) ? dp2 : 1e-99 ;  b = dp / denom             */
        maxsd   %xmm10, %xmm1
        movapd  %xmm0, %xmm2               /* keep dp (needed for z)         */
        divsd   %xmm1, %xmm2               /* b                              */

        /* if (Q(i+1,VELX) < Q(i,VELX))                                      */
        movsd   64(%r8), %xmm3             /* Q(i+1,VELX)                    */
        ucomisd 8(%r8), %xmm3             /* vs Q(i,VELX)                   */
        jp      .Lone                      /* unordered  -> condition false  */
        jae     .Lone                      /* >=         -> condition false  */

        /* z = dp / (Q(i,GAMC) * Q(i,PRES))                                  */
        movsd   40(%r8), %xmm4             /* Q(i,GAMC)                      */
        mulsd   32(%r8), %xmm4            /* * Q(i,PRES)                    */
        movapd  %xmm0, %xmm5               /* dp                             */
        divsd   %xmm4, %xmm5              /* z                              */

        /* a = (0.85 - b) / 0.10 , clamped to [0, 1]                         */
        movapd  %xmm11, %xmm6
        subsd   %xmm2, %xmm6
        divsd   %xmm12, %xmm6
        minsd   %xmm13, %xmm6              /* a = (a < 1.0) ? a : 1.0        */
        maxsd   %xmm9,  %xmm6              /* a = (a > 0.0) ? a : 0.0        */

        /* fz = (0.75 - z) / 0.50 , clamped to <= 1                          */
        movapd  %xmm14, %xmm7
        subsd   %xmm5, %xmm7
        divsd   %xmm15, %xmm7
        minsd   %xmm13, %xmm7              /* fz = (fz < 1.0) ? fz : 1.0     */

        /* f = (a > fz) ? a : fz ;  out = (f < 1.0) ? f : 1.0                */
        maxsd   %xmm7, %xmm6
        minsd   %xmm13, %xmm6
        movsd   %xmm6, (%rdx)
        jmp     .Lnext

.Lone:
        movsd   %xmm13, (%rdx)             /* flat[i] = 1.0                  */

.Lnext:
        addq    $56, %r8                   /* next cell                      */
        addq    $8,  %rdx                  /* next output                    */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_1e99:
        .double 1.0e-99
.LC_085:
        .double 0.85
.LC_010:
        .double 0.10
.LC_one:
        .double 1.0
.LC_075:
        .double 0.75
.LC_050:
        .double 0.50

        .section .note.GNU-stack,"",@progbits

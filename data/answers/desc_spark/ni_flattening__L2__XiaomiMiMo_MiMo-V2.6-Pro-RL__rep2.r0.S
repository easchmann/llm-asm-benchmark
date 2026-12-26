/*
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  q holds the primitive state of the n+4 cells numbered -2 .. n+1,
 *  7 doubles per cell stored consecutively:
 *      0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *      4 pressure, 5 gamma, 6 internal energy
 *  i.e. the value v of cell i is at q[7*(i+2) + v].
 *
 *  Two derived addresses used in the loop (cell stride = 7*8 = 56 bytes):
 *      p(i)     byte offset 8*(7*(i+2)+4) = 56*i + 144
 *      u(i)     byte offset 8*(7*(i+2)+1) = 56*i + 120
 *      gamma(i) byte offset 8*(7*(i+2)+5) = 56*i + 152
 *
 *  For 0 <= i < n:
 *      dp  = |p(i+1) - p(i-1)|
 *      b   = dp / max(eta, |p(i+2) - p(i-2)|),   eta = 1e-99
 *      Z   = dp / (gamma(i) * p(i))
 *      a   = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *      f   = (u(i+1) < u(i)) ? max(a, min(1, (0.75 - Z) / (0.75 - 0.25))) : 1
 *      flat[i] = f
 *
 *  Nothing outside the loop is called; only SSE2 scalar FP is used.
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* ---------- rdi = n, rsi = q, rdx = flat ------------------------ */
        test    %rdi, %rdi
        jle     .Ldone

        /* ---------- constants ------------------------------------------ */
        movabs  $0x7fffffffffffffff, %rax
        movq    %rax,            %xmm15      /* |x| mask                  */
        pxor    %xmm14,          %xmm14      /* 0.0                       */
        movsd   .LC_one(%rip),   %xmm6       /* 1.0                       */
        movsd   .LC_eta(%rip),   %xmm13      /* eta = 1e-99               */
        movsd   .LC_085(%rip),   %xmm10      /* 0.85                      */
        movsd   .LC_075(%rip),   %xmm11      /* 0.75                      */

        movapd  %xmm10,          %xmm8
        subsd   %xmm11,          %xmm8       /* 0.85 - 0.75               */

        movapd  %xmm11,          %xmm9
        subsd   .LC_025(%rip),   %xmm9       /* 0.75 - 0.25  == 0.5       */

        /* ---------- pointers ------------------------------------------ */
        lea     144(%rsi),       %r8         /* &p(0)                     */
        lea     120(%rsi),       %r9         /* &u(0)                     */
        lea     152(%rsi),       %r10        /* &gamma(0)                 */
        mov     %rdx,            %r11        /* flat cursor               */

.Lloop:
        /* five pressures around cell i */
        movsd   -112(%r8),       %xmm0       /* p(i-2)                    */
        movsd   -56(%r8),        %xmm1       /* p(i-1)                    */
        movsd   (%r8),           %xmm2       /* p(i)                      */
        movsd   56(%r8),         %xmm3       /* p(i+1)                    */
        movsd   112(%r8),        %xmm4       /* p(i+2)                    */

        /* dp = |p(i+1) - p(i-1)|                                      */
        movapd  %xmm3,           %xmm5
        subsd   %xmm1,           %xmm5
        andpd   %xmm15,          %xmm5

        /* b = dp / max(eta, |p(i+2) - p(i-2)|)                        */
        subsd   %xmm0,           %xmm4       /* p(i+2) - p(i-2)          */
        andpd   %xmm15,          %xmm4
        maxsd   %xmm13,          %xmm4       /* max(eta, |..|)           */
        movapd  %xmm5,           %xmm7
        divsd   %xmm4,           %xmm7       /* b                        */

        /* Z = dp / (gamma(i) * p(i))                                  */
        mulsd   (%r10),          %xmm2       /* p(i) * gamma(i)          */
        movapd  %xmm5,           %xmm0
        divsd   %xmm2,           %xmm0       /* Z                        */

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))               */
        movapd  %xmm10,          %xmm1
        subsd   %xmm7,           %xmm1       /* 0.85 - b                 */
        divsd   %xmm8,           %xmm1       /* / (0.85 - 0.75)          */
        minsd   %xmm6,           %xmm1       /* min(1, x)                */
        maxsd   %xmm14,          %xmm1       /* a = max(0, min(1, x))    */

        /* c = min(1, (0.75 - Z) / (0.75 - 0.25))                       */
        movapd  %xmm11,          %xmm2
        subsd   %xmm0,           %xmm2       /* 0.75 - Z                 */
        divsd   %xmm9,           %xmm2       /* / (0.75 - 0.25)          */
        minsd   %xmm6,           %xmm2       /* c                        */

        /* x = max(a, c)                    (always in [0,1])           */
        maxsd   %xmm2,           %xmm1

        /* f = (u(i+1) < u(i)) ? x : 1.0    (branch free select)        */
        movsd   (%r9),           %xmm3       /* u(i)                     */
        comisd  56(%r9),         %xmm3       /* u(i) compared with u(i+1)*/
        seta    %al                         /* u(i) > u(i+1) <=> u(i+1)<u(i) */
        movzbl  %al,             %eax
        neg     %rax                        /* 0 or all-ones            */
        movq    %rax,            %xmm3       /* selection mask           */
        movapd  %xmm6,           %xmm4       /* 1.0                      */
        andnpd  %xmm3,           %xmm4       /* cond ? 0.0 : 1.0         */
        maxsd   %xmm4,           %xmm1       /* f                        */

        movsd   %xmm1,           (%r11)      /* flat[i] = f              */

        /* advance to the next cell                                     */
        addq    $56, %r8
        addq    $56, %r9
        addq    $56, %r10
        addq    $8,  %r11
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.LC_one:
        .double 1.0
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_025:
        .double 0.25
.LC_eta:
        .double 1.0e-99

        .section .note.GNU-stack,"",@progbits

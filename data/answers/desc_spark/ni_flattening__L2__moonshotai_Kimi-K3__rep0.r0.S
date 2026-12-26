/* ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat
 * Cell i (0 <= i < n) base double index is 7*(i+2).
 * With rax = q + 56*i (bytes), the needed values are at:
 *   p[i-2] = 32(%rax)    q[7i+4]
 *   u[i]   = 120(%rax)   q[7i+15]
 *   p[i-1] = 88(%rax)    q[7i+11]
 *   p[i]   = 144(%rax)   q[7i+18]
 *   gamma  = 152(%rax)   q[7i+19]
 *   u[i+1] = 176(%rax)   q[7i+22]
 *   p[i+1] = 200(%rax)   q[7i+25]
 *   p[i+2] = 256(%rax)   q[7i+32]
 */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* hoist constants into registers */
    movsd   .Lc085(%rip), %xmm10      /* 0.85                        */
    movsd   .Lc075(%rip), %xmm11      /* 0.75                        */
    movapd  %xmm10, %xmm9
    subsd   %xmm11, %xmm9             /* (0.85 - 0.75), IEEE double  */
    movsd   .Lcone(%rip), %xmm12      /* 1.0                         */
    movsd   .Lceta(%rip), %xmm13      /* eta = 1e-99                 */
    movsd   .Lchalf(%rip), %xmm14     /* (0.75 - 0.25) = 0.5         */
    movabsq $0x7fffffffffffffff, %r8
    movq    %r8, %xmm15               /* fabs mask                   */
    xorpd   %xmm8, %xmm8              /* 0.0                         */

    xorl    %ecx, %ecx                /* i = 0                       */
    movq    %rsi, %rax                /* rax = &q[7*i]               */

    .p2align 4
.Lloop:
    /* xmm0 = dp = |p[i+1] - p[i-1]| */
    movsd   200(%rax), %xmm0
    subsd   88(%rax), %xmm0
    andpd   %xmm15, %xmm0

    /* xmm1 = den = max(eta, |p[i+2] - p[i-2]|) */
    movsd   256(%rax), %xmm1
    subsd   32(%rax), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm13, %xmm1

    /* b = dp / den ; a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2              /* b                           */
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3              /* 0.85 - b                    */
    divsd   %xmm9, %xmm3              /* / (0.85 - 0.75)             */
    minsd   %xmm12, %xmm3             /* min(1, ...)                 */
    maxsd   %xmm8, %xmm3              /* a = max(0, ...)             */

    /* Z = dp / (gamma * p) */
    movsd   152(%rax), %xmm5          /* gamma                       */
    mulsd   144(%rax), %xmm5          /* gamma * p                   */
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6              /* Z                           */

    /* if (u[i+1] < u[i]) ... else f = 1 */
    movsd   176(%rax), %xmm7          /* u[i+1]                      */
    ucomisd 120(%rax), %xmm7          /* u[i+1] ? u[i]               */
    jae     .Lone                     /* u[i+1] >= u[i]  -> f = 1    */

    /* g = min(1, (0.75 - Z)/(0.75 - 0.25)); f = max(a, g) */
    movapd  %xmm11, %xmm4
    subsd   %xmm6, %xmm4              /* 0.75 - Z                    */
    divsd   %xmm14, %xmm4             /* / 0.5                       */
    minsd   %xmm12, %xmm4             /* min(1, ...)                 */
    maxsd   %xmm4, %xmm3              /* f = max(a, g)               */
    jmp     .Lstore

.Lone:
    movapd  %xmm12, %xmm3             /* f = 1                       */

.Lstore:
    movsd   %xmm3, (%rdx,%rcx,8)      /* flat[i] = f                 */
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lcone:  .double 1.0
.Lceta:  .double 1e-99
.Lchalf: .double 0.5

    .section .note.GNU-stack,"",@progbits

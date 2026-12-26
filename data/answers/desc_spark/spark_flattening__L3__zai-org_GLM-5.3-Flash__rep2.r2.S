/* spark_flattening(long n, const double *q, double *flat)

   flat[i] = min over j in {i-1, i, i+1} of:
       d    = |p[j+1] - p[j-1]|
       beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
       z    = d / (gamma[j] * p[j])
       if u[j+1] < u[j-1]:
           v1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
           v2 = min((0.75 - z) / (0.75 - 0.25), 1)
           val = max(v1, v2)
       else:
           val = 1

   Cell c begins at q + 56*(c+3) bytes; fields:
     density +0, u +8, v +16, w +24, p +32, gamma +40, e +48.

   Straight scalar SSE2 loop over cells, three j values unrolled. */

    .text

/* SCJ J : evaluate one j.  rax = q + 56*i, J = 168 + 56*(j-i).
   Scratch: xmm0-5, d saved in xmm4, running min in xmm8.
   Constants: xmm9 abs mask, xmm10 1e-99, xmm11 0.85, xmm12 0.75,
              xmm13 1.0, xmm14 0.85-0.75, xmm15 0.75-0.25. */
.macro SCJ J
    movsd   \J-24(%rax), %xmm0        /* p[j-1] */
    movsd   \J+88(%rax), %xmm1        /* p[j+1] */
    subsd   %xmm0, %xmm1              /* p[j+1]-p[j-1] */
    andpd   %xmm9, %xmm1              /* d */
    movsd   %xmm1, %xmm4              /* keep d */
    movsd   \J+144(%rax), %xmm2       /* p[j+2] */
    movsd   \J-80(%rax), %xmm3        /* p[j-2] */
    subsd   %xmm3, %xmm2              /* p[j+2]-p[j-2] */
    andpd   %xmm9, %xmm2
    maxsd   %xmm10, %xmm2             /* den >= 1e-99 */
    divsd   %xmm2, %xmm1              /* beta */
    movsd   %xmm11, %xmm5             /* 0.85 */
    subsd   %xmm1, %xmm5              /* 0.85 - beta */
    divsd   %xmm14, %xmm5             /* / (0.85 - 0.75) */
    minsd   %xmm13, %xmm5             /* clamp upper */
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm5              /* clamp lower -> v1 in [0,1] */
    movsd   \J+40(%rax), %xmm2        /* gamma[j] */
    movsd   \J+32(%rax), %xmm3        /* p[j] */
    mulsd   %xmm3, %xmm2              /* gamma[j] * p[j] */
    movsd   %xmm4, %xmm3              /* d */
    divsd   %xmm2, %xmm3              /* z */
    movsd   %xmm12, %xmm2             /* 0.75 */
    subsd   %xmm3, %xmm2              /* 0.75 - z */
    divsd   %xmm15, %xmm2             /* / (0.75 - 0.25) */
    minsd   %xmm13, %xmm2             /* capped at 1 -> v2 */
    maxsd   %xmm2, %xmm5              /* max(v1, v2) */
    movsd   \J+64(%rax), %xmm0        /* u[j+1] */
    movsd   \J-48(%rax), %xmm1        /* u[j-1] */
    ucomisd %xmm1, %xmm0
    jae     8f                        /* not (u[j+1] < u[j-1]) -> val = 1 */
    jmp     9f
8:  movsd   %xmm13, %xmm5
9:
    minsd   %xmm5, %xmm8              /* accumulate min over j */
.endm

    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    movapd  .Labsmask(%rip), %xmm9        /* abs mask */
    movsd   .Lc085(%rip), %xmm11          /* 0.85 */
    movsd   .Lc075(%rip), %xmm12          /* 0.75 */
    movsd   .Lcone(%rip), %xmm13          /* 1.0 */
    movsd   .Lcem99(%rip), %xmm10         /* 1e-99 */
    movsd   %xmm11, %xmm14                /* D1 = 0.85 - 0.75 */
    subsd   %xmm12, %xmm14
    movsd   %xmm12, %xmm15                /* D2 = 0.75 - 0.25 */
    movsd   .Lc025(%rip), %xmm0
    subsd   %xmm0, %xmm15

    mov     %rsi, %rax                    /* rax = q + 56*i */
    mov     %rdi, %rcx                    /* cell counter */
.Lloop:
    movsd   %xmm13, %xmm8                 /* acc = 1.0 */
    SCJ     112                           /* j = i-1 */
    SCJ     168                           /* j = i   */
    SCJ     224                           /* j = i+1 */
    movsd   %xmm8, (%rdx)
    add     $56, %rax                     /* next cell of q */
    add     $8, %rdx                      /* next flat entry */
    dec     %rcx
    jne     .Lloop
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .align 8
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lcone:
    .double 1.0
.Lcem99:
    .double 1e-99

.section .rodata
.align 16
const_1e_99: .double 1e-99
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_1: .double 0.1
const_0_5: .double 0.5
const_1_0: .double 1.0
abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    mov     rcx, rdi                /* rcx = n (keep n in rdi for loop comparison) */
    test    rcx, rcx
    jle     .Lend                   /* n <= 0 (should not happen per spec) */

    /* Base pointers for the three arrays (stride 56 bytes = 7*8) */
    lea     r8, [rsi + 32]          /* pressure_base = q + 4*8 */
    lea     r9, [rsi + 8]           /* xvel_base     = q + 1*8 */
    lea     r10, [rsi + 40]         /* gamma_base    = q + 5*8 */
    mov     r11, rdx                /* flat pointer */

    /* Load constants into XMM registers */
    movsd   xmm10, [const_1e_99]    /* 1e-99 */
    movsd   xmm11, [const_0_85]     /* 0.85 */
    movsd   xmm12, [const_0_75]     /* 0.75 */
    movsd   xmm13, [const_0_1]      /* 0.1 */
    movsd   xmm14, [const_0_5]      /* 0.5 */
    movsd   xmm15, [const_1_0]      /* 1.0 */
    movapd  xmm9, [abs_mask]        /* absolute value mask (sign bit clear) */

    /* Loop initialization */
    xor     rcx, rcx                /* i = 0 */
    mov     rax, 14                 /* k7 = (i+2)*7 = 14 for i=0 */

.Louter:
    /* min_val = 1.0 */
    movapd  xmm0, xmm15

    /* ========== First j (j = i-1, k = i+2) ========== */
    /* d = |p[k+1] - p[k-1]| */
    movsd   xmm1, [r8 + rax*8 + 56]
    movsd   xmm8, [r8 + rax*8 - 56]
    subsd   xmm1, xmm8
    andpd   xmm1, xmm9

    /* denom = |p[k+2] - p[k-2]| */
    movsd   xmm2, [r8 + rax*8 + 112]
    movsd   xmm8, [r8 + rax*8 - 112]
    subsd   xmm2, xmm8
    andpd   xmm2, xmm9

    /* denom = max(denom, 1e-99) */
    maxsd   xmm2, xmm10

    /* beta = d / denom */
    movsd   xmm3, xmm1
    divsd   xmm3, xmm2

    /* z = d / (gamma[k] * p[k]) */
    movsd   xmm4, [r10 + rax*8]
    movsd   xmm8, [r8 + rax*8]
    mulsd   xmm4, xmm8
    divsd   xmm1, xmm4              /* xmm1 = z */

    /* if (xvel[k+1] < xvel[k-1]) */
    movsd   xmm4, [r9 + rax*8 + 56]
    movsd   xmm8, [r9 + rax*8 - 56]
    comisd  xmm4, xmm8
    jae     .Lelse1

    /* then branch */
    movsd   xmm5, xmm11             /* 0.85 */
    subsd   xmm5, xmm3              /* 0.85 - beta */
    divsd   xmm5, xmm13             /* / 0.1 */
    xorpd   xmm8, xmm8              /* 0.0 */
    maxsd   xmm5, xmm8              /* clamp low */
    minsd   xmm5, xmm15             /* clamp high */

    movsd   xmm6, xmm12             /* 0.75 */
    subsd   xmm6, xmm1              /* 0.75 - z */
    divsd   xmm6, xmm14             /* / 0.5 */
    minsd   xmm6, xmm15             /* cap at 1 */

    maxsd   xmm5, xmm6
    movsd   xmm7, xmm5              /* val */
    jmp     .Lendj1

.Lelse1:
    movsd   xmm7, xmm15             /* val = 1.0 */

.Lendj1:
    minsd   xmm0, xmm7              /* min_val = min(min_val, val) */

    /* ========== Second j (j = i, k = i+3) ========== */
    add     rax, 7                  /* k7 = (i+3)*7 */

    movsd   xmm1, [r8 + rax*8 + 56]
    movsd   xmm8, [r8 + rax*8 - 56]
    subsd   xmm1, xmm8
    andpd   xmm1, xmm9

    movsd   xmm2, [r8 + rax*8 + 112]
    movsd   xmm8, [r8 + rax*8 - 112]
    subsd   xmm2, xmm8
    andpd   xmm2, xmm9

    maxsd   xmm2, xmm10

    movsd   xmm3, xmm1
    divsd   xmm3, xmm2

    movsd   xmm4, [r10 + rax*8]
    movsd   xmm8, [r8 + rax*8]
    mulsd   xmm4, xmm8
    divsd   xmm1, xmm4

    movsd   xmm4, [r9 + rax*8 + 56]
    movsd   xmm8, [r9 + rax*8 - 56]
    comisd  xmm4, xmm8
    jae     .Lelse2

    movsd   xmm5, xmm11
    subsd   xmm5, xmm3
    divsd   xmm5, xmm13
    xorpd   xmm8, xmm8
    maxsd   xmm5, xmm8
    minsd   xmm5, xmm15

    movsd   xmm6, xmm12
    subsd   xmm6, xmm1
    divsd   xmm6, xmm14
    minsd   xmm6, xmm15

    maxsd   xmm5, xmm6
    movsd   xmm7, xmm5
    jmp     .Lendj2

.Lelse2:
    movsd   xmm7, xmm15

.Lendj2:
    minsd   xmm0, xmm7

    /* ========== Third j (j = i+1, k = i+4) ========== */
    add     rax, 7                  /* k7 = (i+4)*7 */

    movsd   xmm1, [r8 + rax*8 + 56]
    movsd   xmm8, [r8 + rax*8 - 56]
    subsd   xmm1, xmm8
    andpd   xmm1, xmm9

    movsd   xmm2, [r8 + rax*8 + 112]
    movsd   xmm8, [r8 + rax*8 - 112]
    subsd   xmm2, xmm8
    andpd   xmm2, xmm9

    maxsd   xmm2, xmm10

    movsd   xmm3, xmm1
    divsd   xmm3, xmm2

    movsd   xmm4, [r10 + rax*8]
    movsd   xmm8, [r8 + rax*8]
    mulsd   xmm4, xmm8
    divsd   xmm1, xmm4

    movsd   xmm4, [r9 + rax*8 + 56]
    movsd   xmm8, [r9 + rax*8 - 56]
    comisd  xmm4, xmm8
    jae     .Lelse3

    movsd   xmm5, xmm11
    subsd   xmm5, xmm3
    divsd   xmm5, xmm13
    xorpd   xmm8, xmm8
    maxsd   xmm5, xmm8
    minsd   xmm5, xmm15

    movsd   xmm6, xmm12
    subsd   xmm6, xmm1
    divsd   xmm6, xmm14
    minsd   xmm6, xmm15

    maxsd   xmm5, xmm6
    movsd   xmm7, xmm5
    jmp     .Lendj3

.Lelse3:
    movsd   xmm7, xmm15

.Lendj3:
    minsd   xmm0, xmm7

    /* Store result */
    movsd   [r11 + rcx*8], xmm0

    /* Prepare for next i */
    sub     rax, 7                  /* rax = (i+3)*7 = (i+1+2)*7 */
    inc     rcx
    cmp     rcx, rdi                /* rdi = n */
    jl      .Louter

.Lend:
    ret

.size spark_flattening, .-spark_flattening

.section .rodata
.align 16
const_1e_99: .double 1e-99
const_0_85:  .double 0.85
const_0_75:  .double 0.75
const_0_1:   .double 0.1
const_0_5:   .double 0.5
const_1_0:   .double 1.0
abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    mov     %rdi, %rcx                /* rcx = n */
    test    %rcx, %rcx
    jle     .Lend                     /* n <= 0 (should not happen per spec) */

    /* Base pointers for the three arrays (stride 56 bytes = 7*8) */
    lea     32(%rsi), %r8             /* pressure_base = q + 4*8 */
    lea     8(%rsi), %r9              /* xvel_base     = q + 1*8 */
    lea     40(%rsi), %r10            /* gamma_base    = q + 5*8 */
    mov     %rdx, %r11                /* flat pointer */

    /* Load constants into XMM registers */
    movsd   const_1e_99(%rip), %xmm10 /* 1e-99 */
    movsd   const_0_85(%rip), %xmm11  /* 0.85 */
    movsd   const_0_75(%rip), %xmm12  /* 0.75 */
    movsd   const_0_1(%rip), %xmm13   /* 0.1 */
    movsd   const_0_5(%rip), %xmm14   /* 0.5 */
    movsd   const_1_0(%rip), %xmm15   /* 1.0 */
    movapd  abs_mask(%rip), %xmm9     /* absolute value mask (sign bit clear) */

    /* Loop initialization */
    xor     %rcx, %rcx                /* i = 0 */
    mov     $14, %rax                 /* k7 = (i+2)*7 = 14 for i=0 */

.Louter:
    /* min_val = 1.0 */
    movsd   %xmm15, %xmm0

    /* ========== First j (j = i-1, k = i+2) ========== */
    /* d = |p[k+1] - p[k-1]| */
    movsd   56(%r8, %rax, 8), %xmm1
    movsd   -56(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm1
    andpd   %xmm9, %xmm1

    /* denom = |p[k+2] - p[k-2]| */
    movsd   112(%r8, %rax, 8), %xmm2
    movsd   -112(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm2
    andpd   %xmm9, %xmm2

    /* denom = max(denom, 1e-99) */
    maxsd   %xmm10, %xmm2

    /* beta = d / denom */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    /* z = d / (gamma[k] * p[k]) */
    movsd   (%r10, %rax, 8), %xmm4
    movsd   (%r8, %rax, 8), %xmm8
    mulsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm1              /* xmm1 = z */

    /* if (xvel[k+1] < xvel[k-1]) */
    movsd   56(%r9, %rax, 8), %xmm4
    movsd   -56(%r9, %rax, 8), %xmm8
    comisd  %xmm8, %xmm4
    jae     .Lelse1

    /* then branch */
    movsd   %xmm11, %xmm5             /* 0.85 */
    subsd   %xmm3, %xmm5              /* 0.85 - beta */
    divsd   %xmm13, %xmm5             /* / 0.1 */
    xorpd   %xmm8, %xmm8              /* 0.0 */
    maxsd   %xmm8, %xmm5              /* clamp low */
    minsd   %xmm15, %xmm5             /* clamp high */

    movsd   %xmm12, %xmm6             /* 0.75 */
    subsd   %xmm1, %xmm6              /* 0.75 - z */
    divsd   %xmm14, %xmm6             /* / 0.5 */
    minsd   %xmm15, %xmm6             /* cap at 1 */

    maxsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7              /* val */
    jmp     .Lendj1

.Lelse1:
    movsd   %xmm15, %xmm7             /* val = 1.0 */

.Lendj1:
    minsd   %xmm7, %xmm0              /* min_val = min(min_val, val) */

    /* ========== Second j (j = i, k = i+3) ========== */
    add     $7, %rax                  /* k7 = (i+3)*7 */

    movsd   56(%r8, %rax, 8), %xmm1
    movsd   -56(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm1
    andpd   %xmm9, %xmm1

    movsd   112(%r8, %rax, 8), %xmm2
    movsd   -112(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm2
    andpd   %xmm9, %xmm2

    maxsd   %xmm10, %xmm2

    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    movsd   (%r10, %rax, 8), %xmm4
    movsd   (%r8, %rax, 8), %xmm8
    mulsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm1

    movsd   56(%r9, %rax, 8), %xmm4
    movsd   -56(%r9, %rax, 8), %xmm8
    comisd  %xmm8, %xmm4
    jae     .Lelse2

    movsd   %xmm11, %xmm5
    subsd   %xmm3, %xmm5
    divsd   %xmm13, %xmm5
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm5
    minsd   %xmm15, %xmm5

    movsd   %xmm12, %xmm6
    subsd   %xmm1, %xmm6
    divsd   %xmm14, %xmm6
    minsd   %xmm15, %xmm6

    maxsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7
    jmp     .Lendj2

.Lelse2:
    movsd   %xmm15, %xmm7

.Lendj2:
    minsd   %xmm7, %xmm0

    /* ========== Third j (j = i+1, k = i+4) ========== */
    add     $7, %rax                  /* k7 = (i+4)*7 */

    movsd   56(%r8, %rax, 8), %xmm1
    movsd   -56(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm1
    andpd   %xmm9, %xmm1

    movsd   112(%r8, %rax, 8), %xmm2
    movsd   -112(%r8, %rax, 8), %xmm8
    subsd   %xmm8, %xmm2
    andpd   %xmm9, %xmm2

    maxsd   %xmm10, %xmm2

    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    movsd   (%r10, %rax, 8), %xmm4
    movsd   (%r8, %rax, 8), %xmm8
    mulsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm1

    movsd   56(%r9, %rax, 8), %xmm4
    movsd   -56(%r9, %rax, 8), %xmm8
    comisd  %xmm8, %xmm4
    jae     .Lelse3

    movsd   %xmm11, %xmm5
    subsd   %xmm3, %xmm5
    divsd   %xmm13, %xmm5
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm5
    minsd   %xmm15, %xmm5

    movsd   %xmm12, %xmm6
    subsd   %xmm1, %xmm6
    divsd   %xmm14, %xmm6
    minsd   %xmm15, %xmm6

    maxsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm7
    jmp     .Lendj3

.Lelse3:
    movsd   %xmm15, %xmm7

.Lendj3:
    minsd   %xmm7, %xmm0

    /* Store result */
    movsd   %xmm0, (%r11, %rcx, 8)

    /* Prepare for next i */
    sub     $7, %rax                  /* rax = (i+3)*7 = (i+1+2)*7 */
    inc     %rcx
    cmp     %rdi, %rcx                /* rdi = n */
    jl      .Louter

.Lend:
    ret

.size spark_flattening, .-spark_flattening

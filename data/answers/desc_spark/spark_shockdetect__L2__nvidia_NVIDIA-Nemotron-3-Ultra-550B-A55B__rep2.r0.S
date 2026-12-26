.section .rodata
.align 16
const_half:   .double 0.5
const_tenth:  .double 0.1
abs_mask:     .quad 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* Arguments:
       rdi = n (long)
       rsi = q (const double*)
       xmm0 = tiny (double)
       rdx = shock (long*)
    */

    /* Save tiny in xmm1 (caller-saved, so free to use) */
    movapd  %xmm0, %xmm1

    /* Load constants 0.5 and 0.1 */
    movsd   const_half(%rip), %xmm2
    movsd   const_tenth(%rip), %xmm3

    /* ---------- Initialize cell -1 (prev) ---------- */
    /* q[7*(-1+1)+0] = q[0]     -> density */
    /* q[7*(-1+1)+1] = q[8]     -> u */
    /* q[7*(-1+1)+4] = q[32]    -> p */
    /* q[7*(-1+1)+5] = q[40]    -> gamma */
    movsd   0(%rsi), %xmm13       /* rho */
    movsd   8(%rsi), %xmm14       /* u */
    movsd   32(%rsi), %xmm15      /* p */
    movsd   40(%rsi), %xmm12      /* gamma */

    maxsd   %xmm1, %xmm13         /* max(rho, tiny) */
    mulsd   %xmm15, %xmm12        /* gamma * p */
    divsd   %xmm13, %xmm12        /* gamma*p / max(rho, tiny) */
    sqrtsd  %xmm12, %xmm12        /* c = sqrt(...) */

    movapd  %xmm14, %xmm4         /* prev_u */
    movapd  %xmm15, %xmm5         /* prev_p */
    movapd  %xmm12, %xmm6         /* prev_c */

    /* ---------- Initialize cell 0 (curr) ---------- */
    /* q[7*(0+1)+0] = q[56]     -> density */
    /* q[7*(0+1)+1] = q[64]     -> u */
    /* q[7*(0+1)+4] = q[88]     -> p */
    /* q[7*(0+1)+5] = q[96]     -> gamma */
    movsd   56(%rsi), %xmm13      /* rho */
    movsd   64(%rsi), %xmm14      /* u */
    movsd   88(%rsi), %xmm15      /* p */
    movsd   96(%rsi), %xmm12      /* gamma */

    maxsd   %xmm1, %xmm13
    mulsd   %xmm15, %xmm12
    divsd   %xmm13, %xmm12
    sqrtsd  %xmm12, %xmm12

    movapd  %xmm14, %xmm7         /* curr_u */
    movapd  %xmm15, %xmm8         /* curr_p */
    movapd  %xmm12, %xmm9         /* curr_c */

    /* ---------- Loop setup ---------- */
    xor     %rcx, %rcx            /* i = 0 */
    lea     112(%rsi), %r10       /* pointer to cell 1 (i+1 for i=0) */

    test    %rdi, %rdi
    jle     .Lend                 /* n <= 0 (should not happen per spec) */

.Lloop:
    /* ---------- Load cell i+1 (next) ---------- */
    /* r10 points to density of cell i+1 */
    movsd   0(%r10), %xmm13       /* rho */
    movsd   8(%r10), %xmm14       /* u */
    movsd   32(%r10), %xmm15      /* p */
    movsd   40(%r10), %xmm12      /* gamma */

    maxsd   %xmm1, %xmm13
    mulsd   %xmm15, %xmm12
    divsd   %xmm13, %xmm12
    sqrtsd  %xmm12, %xmm12

    movapd  %xmm14, %xmm10        /* next_u */
    movapd  %xmm15, %xmm11        /* next_p */
    /* next_c stays in %xmm12 */

    /* ---------- Compute p_min = min(prev_p, curr_p, next_p) ---------- */
    movsd   %xmm5, %xmm13
    minsd   %xmm8, %xmm13
    minsd   %xmm11, %xmm13        /* p_min in %xmm13 */

    /* ---------- Compute c_min = min(prev_c, curr_c, next_c) ---------- */
    movsd   %xmm6, %xmm14
    minsd   %xmm9, %xmm14
    minsd   %xmm12, %xmm14        /* c_min in %xmm14 */

    /* ---------- D = 0.5 * (next_u - prev_u) ---------- */
    movsd   %xmm10, %xmm15
    subsd   %xmm4, %xmm15
    mulsd   %xmm2, %xmm15         /* D in %xmm15 */

    /* ---------- G = |0.5 * (next_p - prev_p)| ---------- */
    movsd   %xmm11, %xmm0
    subsd   %xmm5, %xmm0
    mulsd   %xmm2, %xmm0
    andpd   abs_mask(%rip), %xmm0 /* G in %xmm0 */

    /* ---------- cond1: G >= 0.5 * p_min ---------- */
    mulsd   %xmm2, %xmm13         /* 0.5 * p_min */
    comisd  %xmm13, %xmm0
    setae   %al
    movzx   %al, %r11d            /* cond1 in %r11d */

    /* ---------- cond2: D <= -0.1 * c_min  <=> D + 0.1*c_min <= 0 ---------- */
    mulsd   %xmm3, %xmm14         /* 0.1 * c_min */
    addsd   %xmm15, %xmm14        /* D + 0.1*c_min */
    xorpd   %xmm15, %xmm15        /* zero */
    comisd  %xmm15, %xmm14
    setbe   %al
    movzx   %al, %eax             /* cond2 in %eax */

    /* ---------- Combine conditions ---------- */
    and     %r11d, %eax           /* eax = 1 if both true else 0 */

    /* ---------- Store shock[i] ---------- */
    mov     %rax, (%rdx,%rcx,8)

    /* ---------- Shift registers for next iteration ---------- */
    movapd  %xmm7, %xmm4          /* prev_u = curr_u */
    movapd  %xmm8, %xmm5          /* prev_p = curr_p */
    movapd  %xmm9, %xmm6          /* prev_c = curr_c */

    movapd  %xmm10, %xmm7         /* curr_u = next_u */
    movapd  %xmm11, %xmm8         /* curr_p = next_p */
    movapd  %xmm12, %xmm9         /* curr_c = next_c */

    /* ---------- Advance loop ---------- */
    add     $56, %r10             /* next cell */
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Lend:
    ret

.size spark_shockdetect, .-spark_shockdetect

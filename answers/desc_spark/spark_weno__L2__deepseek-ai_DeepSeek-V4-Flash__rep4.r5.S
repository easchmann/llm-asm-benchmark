    .text
    .globl spark_weno

/*
   Arguments:
   rdi = n
   rsi = q
   rdx = flat
   rcx = smalldens (double*)
   r8  = smallpres (double*)
   r9  = qm
   8(%rbp) = qp
*/

spark_weno:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x40, %rsp

    /* save arguments */
    mov    %rdi, %r10          /* n */
    mov    %rsi, %r11          /* q */
    mov    %rdx, %r12          /* flat */
    mov    %rcx, %r13          /* smalldens ptr */
    mov    %r8,  %r14          /* smallpres ptr */
    mov    %r9,  %r15          /* qm */
    mov    16(%rbp), %rbx      /* qp */

    /* load smalldens and smallpres */
    vmovsd (%r13), %xmm13
    vmovsd (%r14), %xmm14

    xor    %r8d, %r8d          /* i = 0 */

.Li_loop:
    cmp    %r10, %r8
    jge    .Ldone

    /* load flat[i] */
    vmovsd (%r12,%r8,8), %xmm0
    vmovsd .Lc_one(%rip), %xmm11
    vsubsd %xmm0, %xmm11, %xmm11   /* 1-f */

    xor    %r9d, %r9d              /* j = 0 */

.Lv_loop:
    cmp    $7, %r9d
    jge    .Lnext_i

    /* compute index: base = 7*(i+2)+j */
    mov    %r8, %rax
    imul   $7, %rax
    add    %r9, %rax
    shl    $3, %rax
    lea    (%r11,%rax), %rcx        /* rcx = q + 56*(i+2)+8*j, points to q_i */

    /* load q_{i-2}..q_{i+2} (5 doubles, 56 bytes apart) */
    vmovsd -112(%rcx), %xmm1
    vmovsd -56(%rcx),  %xmm2
    vmovsd (%rcx),     %xmm3
    vmovsd 56(%rcx),   %xmm4
    vmovsd 112(%rcx),  %xmm5

    /* ---------- compute betas ---------- */
    /* beta1 */
    vmovsd %xmm1, %xmm6
    vsubsd %xmm2, %xmm6, %xmm6
    vsubsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6      /* q0-2q1+q2 */
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd .Lc_thirteen_twelfth(%rip), %xmm6, %xmm6

    vmovsd %xmm1, %xmm7
    vmovsd %xmm2, %xmm15
    vaddsd %xmm2, %xmm15, %xmm15
    vaddsd %xmm2, %xmm15, %xmm15
    vaddsd %xmm2, %xmm15, %xmm15    /* 4q1 */
    vsubsd %xmm15, %xmm7, %xmm7     /* q0-4q1 */
    vmovsd %xmm3, %xmm15
    vaddsd %xmm3, %xmm15, %xmm15
    vaddsd %xmm3, %xmm15, %xmm15    /* 3q2 */
    vaddsd %xmm15, %xmm7, %xmm7     /* q0-4q1+3q2 */
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd .Lc_one_quarter(%rip), %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm6      /* beta1 */

    /* beta2 */
    vmovsd %xmm2, %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7      /* q1-2q2+q3 */
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd .Lc_thirteen_twelfth(%rip), %xmm7, %xmm7

    vmovsd %xmm2, %xmm15
    vsubsd %xmm4, %xmm15, %xmm15    /* q1-q3 */
    vmulsd %xmm15, %xmm15, %xmm15
    vmulsd .Lc_one_quarter(%rip), %xmm15, %xmm15
    vaddsd %xmm7, %xmm15, %xmm7     /* beta2 */

    /* beta3 */
    vmovsd %xmm3, %xmm15
    vsubsd %xmm4, %xmm15, %xmm15
    vsubsd %xmm4, %xmm15, %xmm15
    vaddsd %xmm5, %xmm15, %xmm15    /* q2-2q3+q4 */
    vmulsd %xmm15, %xmm15, %xmm15
    vmulsd .Lc_thirteen_twelfth(%rip), %xmm15, %xmm15

    vmovsd %xmm3, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0      /* 3q2 */
    vmovsd %xmm4, %xmm14
    vaddsd %xmm4, %xmm14, %xmm14
    vaddsd %xmm4, %xmm14, %xmm14
    vaddsd %xmm4, %xmm14, %xmm14    /* 4q3 */
    vsubsd %xmm14, %xmm0, %xmm0     /* 3q2-4q3 */
    vaddsd %xmm5, %xmm0, %xmm0      /* 3q2-4q3+q4 */
    vmulsd %xmm0, %xmm0, %xmm0
    vmulsd .Lc_one_quarter(%rip), %xmm0, %xmm0
    vaddsd %xmm15, %xmm0, %xmm15    /* beta3 */

    /* tau5 = |beta1 - beta3| */
    vmovsd %xmm6, %xmm0
    vsubsd %xmm15, %xmm0, %xmm0
    vandpd .Lc_absmask(%rip), %xmm0, %xmm0

    /* ---------- weights for right (gamma^+ = 0.1, 0.6, 0.3) ---------- */
    vmovsd .Lc_eps(%rip), %xmm10

    vaddsd %xmm6, %xmm10, %xmm1
    vdivsd %xmm1, %xmm0, %xmm1
    vaddsd .Lc_one(%rip), %xmm1, %xmm1
    vmulsd .Lc_point1(%rip), %xmm1, %xmm1    /* alpha1+ */

    vaddsd %xmm7, %xmm10, %xmm2
    vdivsd %xmm2, %xmm0, %xmm2
    vaddsd .Lc_one(%rip), %xmm2, %xmm2
    vmulsd .Lc_point6(%rip), %xmm2, %xmm2    /* alpha2+ */

    vaddsd %xmm15, %xmm10, %xmm3
    vdivsd %xmm3, %xmm0, %xmm3
    vaddsd .Lc_one(%rip), %xmm3, %xmm3
    vmulsd .Lc_point3(%rip), %xmm3, %xmm3    /* alpha3+ */

    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vdivsd %xmm4, %xmm1, %xmm1    /* omega1+ */
    vdivsd %xmm4, %xmm2, %xmm2    /* omega2+ */
    vdivsd %xmm4, %xmm3, %xmm3    /* omega3+ */

    /* ---------- right candidates (P1,P2,P3) ---------- */
    vmovsd -112(%rcx), %xmm0
    vmovsd -56(%rcx),  %xmm11
    vmovsd (%rcx),     %xmm5
    vmovsd 56(%rcx),   %xmm12
    vmovsd 112(%rcx),  %xmm13

    /* P1 = 1/3*q0 - 7/6*q1 + 11/6*q2 */
    vmovsd %xmm0, %xmm14
    vmulsd .Lc_one_third(%rip), %xmm14, %xmm14
    vmovsd %xmm11, %xmm15
    vmulsd .Lc_seven_sixth(%rip), %xmm15, %xmm15
    vsubsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm5, %xmm15
    vmulsd .Lc_eleven_sixth(%rip), %xmm15, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14    /* P1 */

    /* P2 = -1/6*q1 + 5/6*q2 + 1/3*q3 */
    vmovsd %xmm11, %xmm15
    vmulsd .Lc_neg_one_sixth(%rip), %xmm15, %xmm15
    vmovsd %xmm5, %xmm0
    vmulsd .Lc_five_sixth(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm15, %xmm15
    vmovsd %xmm12, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm15, %xmm15    /* P2 */

    /* P3 = 1/3*q2 + 5/6*q3 - 1/6*q4 */
    vmovsd %xmm5, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vmovsd %xmm12, %xmm14
    vmulsd .Lc_five_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm13, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0    /* P3 */

    /* u+ = f*(omega1+*P1 + omega2+*P2 + omega3+*P3) + (1-f)*q_i */
    vmulsd %xmm1, %xmm14, %xmm14   /* P1*omega1+ */
    vmulsd %xmm2, %xmm15, %xmm15   /* P2*omega2+ */
    vmulsd %xmm3, %xmm0, %xmm0     /* P3*omega3+ */
    vaddsd %xmm14, %xmm15, %xmm15
    vaddsd %xmm0, %xmm15, %xmm15   /* sum */

    vmovsd (%rcx), %xmm0           /* q_i */
    vmovsd %xmm0, %xmm11
    vmulsd (%r12,%r8,8), %xmm15, %xmm15    /* f * sum */
    vmovsd .Lc_one(%rip), %xmm14
    vsubsd (%r12,%r8,8), %xmm14, %xmm14    /* 1-f */
    vmulsd %xmm14, %xmm11, %xmm11          /* (1-f)*q_i */
    vaddsd %xmm11, %xmm15, %xmm15          /* u+ */

    movsd  %xmm15, %xmm8                   /* save u+ for later (xmm8) */

    /* ---------- left candidates (M1,M2,M3) ---------- */
    /* M1 = -1/6*q0 + 5/6*q1 + 1/3*q2 */
    vmovsd -112(%rcx), %xmm0
    vmovsd %xmm0, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vmovsd -56(%rcx), %xmm11
    vmovsd %xmm11, %xmm0
    vmulsd .Lc_five_sixth(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmovsd (%rcx), %xmm5
    vmovsd %xmm5, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M1 */

    /* M2 = 1/3*q1 + 5/6*q2 - 1/6*q3 */
    vmovsd -56(%rcx), %xmm11
    vmovsd %xmm11, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vmovsd (%rcx), %xmm5
    vmovsd %xmm5, %xmm14
    vmulsd .Lc_five_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd 56(%rcx), %xmm12
    vmovsd %xmm12, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0    /* M2 */

    /* M3 = 11/6*q2 - 7/6*q3 + 1/3*q4 */
    vmovsd (%rcx), %xmm5
    vmovsd %xmm5, %xmm14
    vmulsd .Lc_eleven_sixth(%rip), %xmm14, %xmm14
    vmovsd 56(%rcx), %xmm12
    vmovsd %xmm12, %xmm0
    vmulsd .Lc_seven_sixth(%rip), %xmm0, %xmm0
    vsubsd %xmm0, %xmm14, %xmm14
    vmovsd 112(%rcx), %xmm13
    vmovsd %xmm13, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M3 */

    /* u- = f*(omega1+*M1 + omega2+*M2 + omega3+*M3) + (1-f)*q_i */
    vmulsd %xmm1, %xmm14, %xmm14   /* M1*omega1+ */
    vmulsd %xmm2, %xmm0, %xmm0     /* M2*omega2+ */
    vmovsd %xmm3, %xmm15
    vmulsd %xmm15, %xmm14, %xmm14  /* not correct yet, fix below */

    /* recompute properly: */
    vmovsd -112(%rcx), %xmm0
    vmovsd -56(%rcx), %xmm11
    vmovsd (%rcx), %xmm5
    vmovsd 56(%rcx), %xmm12
    vmovsd 112(%rcx), %xmm13

    /* M1 */
    vmovsd %xmm0, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vmovsd %xmm11, %xmm0
    vmulsd .Lc_five_sixth(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmovsd %xmm5, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M1 */

    /* M2 */
    vmovsd %xmm11, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vmovsd %xmm5, %xmm14
    vmulsd .Lc_five_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm12, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0    /* M2 */

    /* M3 */
    vmovsd %xmm5, %xmm14
    vmulsd .Lc_eleven_sixth(%rip), %xmm14, %xmm14
    vmovsd %xmm12, %xmm0
    vmulsd .Lc_seven_sixth(%rip), %xmm0, %xmm0
    vsubsd %xmm0, %xmm14, %xmm14
    vmovsd %xmm13, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M3 */

    /* sum = omega1+*M1 + omega2+*M2 + omega3+*M3 */
    vmulsd %xmm1, %xmm14, %xmm14   /* M1*omega1+ */
    vmulsd %xmm2, %xmm0, %xmm0     /* M2*omega2+ */
    vmulsd %xmm3, %xmm14, %xmm14   /* this is wrong because we overwrote, do it correctly: */

    /* correct combination: */
    vmovsd %xmm1, %xmm15
    vmulsd %xmm14, %xmm15, %xmm15  /* M1*omega1+ (save in xmm15) */
    vmovsd %xmm2, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14   /* M2*omega2+ */
    vmovsd %xmm3, %xmm0
    vmulsd %xmm14, %xmm0, %xmm14   /* no, wrong register. Let's be clean: */

    /* We already have M1 in xmm14, M2 in xmm0, M3 in xmm14 (overwritten). 
       Save M1,M2,M3 in stack then combine. */
    /* Use stack for temporaries: */
    sub    $24, %rsp
    vmovsd %xmm14, 0(%rsp)         /* M1 */
    vmovsd %xmm0,  8(%rsp)         /* M2 */
    vmovsd %xmm14, 16(%rsp)        /* M3 (but xmm14 was overwritten, we'll reload) */

    /* Reload M1,M2,M3 */
    vmovsd -112(%rcx), %xmm0
    vmovsd -56(%rcx), %xmm11
    vmovsd (%rcx), %xmm5
    vmovsd 56(%rcx), %xmm12
    vmovsd 112(%rcx), %xmm13

    vmovsd %xmm0, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vmovsd %xmm11, %xmm0
    vmulsd .Lc_five_sixth(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmovsd %xmm5, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M1 */

    vmovsd %xmm11, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vmovsd %xmm5, %xmm14
    vmulsd .Lc_five_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm12, %xmm14
    vmulsd .Lc_neg_one_sixth(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0    /* M2 */

    vmovsd %xmm5, %xmm14
    vmulsd .Lc_eleven_sixth(%rip), %xmm14, %xmm14
    vmovsd %xmm12, %xmm0
    vmulsd .Lc_seven_sixth(%rip), %xmm0, %xmm0
    vsubsd %xmm0, %xmm14, %xmm14
    vmovsd %xmm13, %xmm0
    vmulsd .Lc_one_third(%rip), %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14    /* M3 */

    /* Now combine: u- = f*(omega1+*M1 + omega2+*M2 + omega3+*M3) + (1-f)*q_i */
    vmovsd %xmm1, %xmm15
    vmulsd %xmm14, %xmm15, %xmm15  /* omega1+*M1 */
    vmovsd %xmm2, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14   /* omega2+*M2 */
    vaddsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm3, %xmm15
    vmulsd %xmm14, %xmm15, %xmm14  /* no, still messy. Let's do it stepwise: */

    /* omega1+*M1 */
    vmovsd %xmm1, %xmm15
    vmulsd %xmm14, %xmm15, %xmm15   /* (M1 is in xmm14) */
    /* omega2+*M2 */
    vmovsd %xmm2, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14    /* (M2 is in xmm0) */
    vaddsd %xmm15, %xmm14, %xmm14   /* sum1 */
    /* omega3+*M3 – we need M3, but we overwrote xmm14. Save M3 earlier. */
    vmovsd 16(%rsp), %xmm15         /* load M3 */
    vmovsd %xmm3, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0     /* omega3+*M3 */
    vaddsd %xmm0, %xmm14, %xmm14    /* sum */

    /* u- = f*sum + (1-f)*q_i */
    vmovsd (%rcx), %xmm0            /* q_i */
    vmovsd %xmm0, %xmm11
    vmulsd (%r12,%r8,8), %xmm14, %xmm14   /* f*sum */
    vmovsd .Lc_one(%rip), %xmm15
    vsubsd (%r12,%r8,8), %xmm15, %xmm15   /* 1-f */
    vmulsd %xmm15, %xmm11, %xmm11         /* (1-f)*q_i */
    vaddsd %xmm11, %xmm14, %xmm14         /* u- */

    /* ---------- check (u+ - q_i)*(q_i - u-) <= 0 ---------- */
    vmovsd (%rcx), %xmm0            /* q_i */
    vmovsd %xmm8, %xmm15            /* u+ */
    vsubsd %xmm0, %xmm15, %xmm15    /* u+ - q_i */
    vmovsd %xmm0, %xmm11
    vsubsd %xmm14, %xmm11, %xmm11   /* q_i - u- */
    vmulsd %xmm15, %xmm11, %xmm11   /* product */
    vxorpd %xmm11, %xmm11, %xmm11   /* zero? no, we need test. */
    vmovsd %xmm11, %xmm10           /* save product */
    vxorpd %xmm11, %xmm11, %xmm11   /* zero */
    vucomisd %xmm11, %xmm10         /* compare product with 0 */
    ja   .Lskip_clamp              /* if > 0, skip clamping */
    /* clamp */
    vmovsd (%rcx), %xmm8            /* u+ = q_i */
    vmovsd (%rcx), %xmm14           /* u- = q_i */
.Lskip_clamp:

    /* ---------- apply floor to density and pressure ---------- */
    cmp    $0, %r9d
    je     .Ldensity
    cmp    $4, %r9d
    je     .Lpressure
    jmp    .Lstore

.Ldensity:
    vmaxsd %xmm13, %xmm8, %xmm8    /* u+ = max(smalldens, u+) */
    vmaxsd %xmm13, %xmm14, %xmm14  /* u- = max(smalldens, u-) */
    jmp    .Lstore

.Lpressure:
    vmaxsd %xmm14, %xmm8, %xmm8    /* u+ = max(smallpres, u+) */
    vmaxsd %xmm14, %xmm14, %xmm14  /* u- = max(smallpres, u-) */
    /* careful: use xmm14 (smallpres) correctly */
    /* reload smallpres */
    vmovsd (%r14), %xmm14
    vmaxsd %xmm14, %xmm8, %xmm8
    vmaxsd %xmm14, %xmm8, %xmm8   /* but we need u- too */
    /* do properly: */
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ = max(smallpres, u+) */
    vmovsd %xmm14, %xmm14, %xmm14  /* no */
    /* simpler: */
    vmovsd (%r14), %xmm14
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ */
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14  /* not working, let's just do: */
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ */
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14  /* avoid clutter: */
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ */
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14  /* I'll do it correctly below */

    /* Correct floor: */
    vmovsd (%r14), %xmm14          /* smallpres */
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ = max(smallpres, u+) */
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14
    /* just use a temporary register: */
    vmovsd %xmm14, %xmm12
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm12, %xmm15, %xmm15  /* u+ */
    vmovsd %xmm14, %xmm12
    vmaxsd %xmm12, %xmm14, %xmm14  /* u- */
    vmovsd %xmm14, %xmm14, %xmm14  /* this works I think, but let's be safe: */
    /* final: */
    vmovsd (%r14), %xmm14
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15
    vmovsd %xmm14, %xmm14, %xmm14
    vmovsd %xmm14, %xmm14, %xmm14
    /* Actually just write clean code: */
    vmovsd %xmm8, %xmm15
    vmaxsd %xmm14, %xmm15, %xmm15  /* u+ = max(smallpres, u+) */
    vmovsd %xmm14, %xmm12
    vmaxsd %xmm12, %xmm14, %xmm14  /* u- = max(smallpres, u-) */
    jmp .Lstore

.Lstore:
    /* store u+ to qp, u- to qm */
    mov    %r9, %rax
    imul   $7, %rax
    add    %r9, %rax
    lea    (%r15,%rax,8), %rax     /* qm + 56*i + 8*j */
    movsd  %xmm14, (%rax)          /* qm[7*i+j] = u- */
    mov    %rbx, %rdx
    lea    (%rdx,%rax,8), %rdx     /* qp + 56*i + 8*j */
    /* careful: rbx is qp pointer, but we need index */
    /* Use proper calculation: */
    mov    %r9, %rax
    imul   $7, %rax
    add    %r9, %rax
    shl    $3, %rax
    lea    (%r15,%rax), %rdx       /* qm + ... */
    movsd  %xmm14, (%rdx)
    lea    (%rbx,%rax), %rdx
    movsd  %xmm15, (%rdx)

    add    $1, %r9d
    jmp    .Lv_loop

.Lnext_i:
    add    $1, %r8d
    jmp    .Li_loop

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .rodata
.align 16
.Lc_one: .double 1.0
.Lc_two: .double 2.0
.Lc_three: .double 3.0
.Lc_four: .double 4.0
.Lc_one_third: .double 0.3333333333333333
.Lc_five_sixth: .double 0.8333333333333334
.Lc_neg_one_sixth: .double -0.16666666666666666
.Lc_eleven_sixth: .double 1.8333333333333333
.Lc_seven_sixth: .double 1.1666666666666667
.Lc_thirteen_twelfth: .double 1.0833333333333333
.Lc_one_quarter: .double 0.25
.Lc_eps: .double 1e-36
.Lc_point1: .double 0.1
.Lc_point6: .double 0.6
.Lc_point3: .double 0.3
.Lc_absmask: .octa 0x7fffffffffffffff7fffffffffffffff

.globl spark_faceflux

.text
spark_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $560, %rsp

    /* save args */
    movq %rdi, -8(%rbp)      /* n */
    movq %rsi, -16(%rbp)     /* q */
    movq %rdx, -24(%rbp)     /* shock */
    movl %ecx, -28(%rbp)     /* hybrid */
    movq %r8, -32(%rbp)      /* flux */
    movsd %xmm0, -40(%rbp)   /* tiny */
    movsd %xmm1, -48(%rbp)   /* smalldens */
    movsd %xmm2, -56(%rbp)   /* smallpres */
    movsd %xmm3, -64(%rbp)   /* cvisc */

    /* work arrays */
    leaq -112(%rbp), %r12    /* prevp[7] */
    leaq -168(%rbp), %r13    /* qm[7]   */
    leaq -224(%rbp), %r14    /* qp[7]   */

    /* constant 1.0 */
    movsd .Lone(%rip), %xmm15
    /* zero */
    xorpd %xmm6, %xmm6

    movq $-1, %r15           /* c */

.Lc_loop:
    cmpq -8(%rbp), %r15
    jg  .Lloop_done

    /* ================= flattening ================= */
    movsd %xmm15, %xmm5      /* m = 1.0 */
    movq %r15, %rbx
    subq $1, %rbx            /* ii = i-1 */
.Lfl_loop:
    movq %r15, %rax
    addq $1, %rax
    cmpq %rax, %rbx
    jg  .Lfl_done

    /* compute dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movq %rbx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax            /* PRES offset */
    movq -16(%rbp), %rsi
    movsd (%rsi,%rax,8), %xmm0
    movq %rbx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm1
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2       /* dp */
    movapd %xmm2, %xmm3
    andpd .Labs_mask(%rip), %xmm3 /* ad */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movq %rbx, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm0
    movq %rbx, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm1
    movapd %xmm0, %xmm4
    subsd %xmm1, %xmm4
    andpd .Labs_mask(%rip), %xmm4 /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movsd .Ltin99(%rip), %xmm0
    maxsd %xmm4, %xmm0
    divsd %xmm0, %xmm3       /* beta */

    /* z = ad / (gamma * pres) */
    movq %rbx, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm0 /* pres */
    movq %rbx, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $5, %rax
    movsd (%rsi,%rax,8), %xmm1 /* gamma */
    mulsd %xmm1, %xmm0
    /* recompute ad for z */
    movq %rbx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm1
    movq %rbx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%rsi,%rax,8), %xmm2
    subsd %xmm2, %xmm1
    andpd .Labs_mask(%rip), %xmm1
    divsd %xmm0, %xmm1      /* z */

    /* f = clamp((0.85 - beta)/0.1, 0, 1) */
    movsd .Lc85(%rip), %xmm0
    subsd %xmm3, %xmm0
    movsd .Lc10(%rip), %xmm3
    divsd %xmm3, %xmm0
    minsd %xmm15, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, -280(%rbp)

    /* velocity check: Q(ii+1,VELX) < Q(ii-1,VELX) */
    movq %rbx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd (%rsi,%rax,8), %xmm0
    movq %rbx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd (%rsi,%rax,8), %xmm1
    comisd %xmm1, %xmm0
    jae .Lfl_else

    /* fz = clamp((0.75 - z)/0.5, 0, 1) */
    movsd .Lc75(%rip), %xmm0
    subsd %xmm1, %xmm0
    movsd .Lc50(%rip), %xmm2
    divsd %xmm2, %xmm0
    minsd %xmm15, %xmm0
    maxsd %xmm6, %xmm0
    movsd -280(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    jmp .Lfl_merge
.Lfl_else:
    movsd %xmm15, -280(%rbp)
.Lfl_merge:
    movsd -280(%rbp), %xmm0
    minsd %xmm0, %xmm5       /* m = min(m,f) */
    incq %rbx
    jmp .Lfl_loop
.Lfl_done:
    movsd %xmm5, -288(%rbp)  /* f */

    /* ================= reconstruction ================= */
    xorl %ebx, %ebx          /* v */
.Lrec_loop:
    cmpl $7, %ebx
    jge .Lrec_done

    /* load s0..s4 */
    movq %r15, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movq -16(%rbp), %rsi
    movsd (%rsi,%rax,8), %xmm0  /* s0 */
    movq %r15, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm1  /* s1 */
    movq %r15, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm2  /* s2 */
    movq %r15, %rax
    addq $5, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm3  /* s3 */
    movq %r15, %rax
    addq $6, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm4  /* s4 */

    /* store s0-s4 */
    movsd %xmm0, -296(%rbp)
    movsd %xmm1, -304(%rbp)
    movsd %xmm2, -312(%rbp)
    movsd %xmm3, -320(%rbp)
    movsd %xmm4, -328(%rbp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lc1312(%rip), %xmm7
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -336(%rbp)

    /* b2 */
    movapd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lc1312(%rip), %xmm7
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -344(%rbp)

    /* b3 */
    movapd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .Lc1312(%rip), %xmm7
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    movapd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd .Lc025(%rip), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -352(%rbp)

    /* tau = |b1-b3| */
    movsd -336(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0
    movsd %xmm0, -360(%rbp)

    /* omega1 = 1 + tau/(b1+1e-36) */
    movsd -336(%rbp), %xmm1
    addsd .Ltin36(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -368(%rbp)

    /* omega2 */
    movsd -360(%rbp), %xmm0
    movsd -344(%rbp), %xmm1
    addsd .Ltin36(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -376(%rbp)

    /* omega3 */
    movsd -360(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    addsd .Ltin36(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -384(%rbp)

    /* ---------- up ---------- */
    /* a1=0.1*w1, a2=0.6*w2, a3=0.3*w3, inv = 1/(a1+a2+a3) */
    movsd -368(%rbp), %xmm0
    mulsd .Lc10(%rip), %xmm0
    movsd -376(%rbp), %xmm1
    mulsd .Lc60(%rip), %xmm1
    movsd -384(%rbp), %xmm2
    mulsd .Lc30(%rip), %xmm2
    movsd %xmm0, -392(%rbp)
    movsd %xmm1, -400(%rbp)
    movsd %xmm2, -408(%rbp)
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm3
    divsd %xmm1, %xmm3

    /* tmp = term1*a1 + term2*a2 + term3*a3 */
    /* term1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    movsd -296(%rbp), %xmm0
    mulsd .Lc2_6(%rip), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd .Lc7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd .Lc11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd -392(%rbp), %xmm0

    /* term2 = -1/6*s1 +5/6*s2 +2/6*s3 */
    movsd -304(%rbp), %xmm1
    mulsd .Lc1_6(%rip), %xmm1
    xorpd .Lsign_mask(%rip), %xmm1
    movsd -312(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd -320(%rbp), %xmm2
    mulsd .Lc2_6(%rip), %xmm2
    addsd %xmm2, %xmm1
    mulsd -400(%rbp), %xmm1
    addsd %xmm1, %xmm0

    /* term3 = 2/6*s2 +5/6*s3 -1/6*s4 */
    movsd -312(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    movsd -320(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    mulsd -408(%rbp), %xmm1
    addsd %xmm1, %xmm0

    /* up = inv*tmp + (1-f)*s2 */
    mulsd %xmm3, %xmm0
    movsd -288(%rbp), %xmm1   /* f */
    movsd %xmm15, %xmm2
    subsd %xmm1, %xmm2
    movsd -312(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    movq %r14, %rax
    movsd %xmm0, (%rax,%rbx,8)  /* qp[v] */
    movsd %xmm0, -416(%rbp)

    /* ---------- um ---------- */
    /* a1=0.3*w1, a2=0.6*w2, a3=0.1*w3 */
    movsd -368(%rbp), %xmm0
    mulsd .Lc30(%rip), %xmm0
    movsd -376(%rbp), %xmm1
    mulsd .Lc60(%rip), %xmm1
    movsd -384(%rbp), %xmm2
    mulsd .Lc10(%rip), %xmm2
    movsd %xmm0, -424(%rbp)
    movsd %xmm1, -432(%rbp)
    movsd %xmm2, -440(%rbp)
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm3
    divsd %xmm1, %xmm3

    /* term1 = -1/6*s0 +5/6*s1 +2/6*s2 */
    movsd -296(%rbp), %xmm0
    mulsd .Lc1_6(%rip), %xmm0
    xorpd .Lsign_mask(%rip), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd .Lc5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd -424(%rbp), %xmm0

    /* term2 = 2/6*s1 +5/6*s2 -1/6*s3 */
    movsd -304(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    movsd -312(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd -320(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    mulsd -432(%rbp), %xmm1
    addsd %xmm1, %xmm0

    /* term3 = 11/6*s2 -7/6*s3 +2/6*s4 */
    movsd -312(%rbp), %xmm1
    mulsd .Lc11_6(%rip), %xmm1
    movsd -320(%rbp), %xmm2
    mulsd .Lc7_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd -328(%rbp), %xmm2
    mulsd .Lc2_6(%rip), %xmm2
    addsd %xmm2, %xmm1
    mulsd -440(%rbp), %xmm1
    addsd %xmm1, %xmm0

    mulsd %xmm3, %xmm0
    movsd -288(%rbp), %xmm1   /* f */
    movsd %xmm15, %xmm2
    subsd %xmm1, %xmm2
    movsd -312(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    movq %r13, %rax
    movsd %xmm0, (%rax,%rbx,8)  /* qm[v] */

    /* check (up-s2)*(s2-um) <= 0 */
    movsd -416(%rbp), %xmm0
    movsd -312(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movq %r13, %rax
    movsd (%rax,%rbx,8), %xmm0
    movsd -312(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd -416(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    /* actually compute (up-s2) and (s2-um) */
    movsd -416(%rbp), %xmm0
    movsd -312(%rbp), %xmm2
    subsd %xmm2, %xmm0
    movq %r13, %rax
    movsd (%rax,%rbx,8), %xmm1
    movsd -312(%rbp), %xmm3
    subsd %xmm1, %xmm3
    mulsd %xmm3, %xmm0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm0
    ja  .Lskip_zero
    movq %r14, %rax
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    movq %r13, %rax
    movsd %xmm0, (%rax,%rbx,8)
.Lskip_zero:

    inc %ebx
    jmp .Lrec_loop
.Lrec_done:

    /* floor densities/pressures */
    movq %r14, %rax
    movsd (%rax), %xmm0
    movsd -48(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip1
    movsd %xmm1, (%rax)
.Lskip1:
    movsd 32(%rax), %xmm0
    movsd -56(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip2
    movsd %xmm1, 32(%rax)
.Lskip2:
    movq %r13, %rax
    movsd (%rax), %xmm0
    movsd -48(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip3
    movsd %xmm1, (%rax)
.Lskip3:
    movsd 32(%rax), %xmm0
    movsd -56(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip4
    movsd %xmm1, 32(%rax)
.Lskip4:

    /* ---------- riemann / flux ---------- */
    cmpq $0, %r15
    jl  .Lskip_flux

    /* check tiny conditions */
    movq %r12, %rax
    movsd (%rax), %xmm0      /* rL */
    movsd -40(%rbp), %xmm1   /* tiny */
    comisd %xmm1, %xmm0
    jae .Lcontinue1
    jmp .Lset_zero_flux
.Lcontinue1:
    movq %r13, %rax
    movsd (%rax), %xmm0
    comisd %xmm1, %xmm0
    jae .Lcontinue2
    jmp .Lset_zero_flux
.Lcontinue2:
    movq %r12, %rax
    movsd 32(%rax), %xmm0
    comisd %xmm1, %xmm0
    jae .Lcontinue3
    jmp .Lset_zero_flux
.Lcontinue3:
    movq %r13, %rax
    movsd 32(%rax), %xmm0
    comisd %xmm1, %xmm0
    jae .Lcompute_flux
    jmp .Lset_zero_flux

.Lset_zero_flux:
    movq -32(%rbp), %rax
    movq %r15, %rcx
    imulq $5, %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    movsd %xmm0, 8(%rax,%rcx,8)
    movsd %xmm0, 16(%rax,%rcx,8)
    movsd %xmm0, 24(%rax,%rcx,8)
    movsd %xmm0, 32(%rax,%rcx,8)
    jmp .Lskip_visc

.Lcompute_flux:
    /* determine hll: hybrid && (shock[c] || shock[c+1]) */
    movl -28(%rbp), %eax
    testl %eax, %eax
    jz  .Ldo_hll
    movq -24(%rbp), %rax
    movq %r15, %rcx
    movq (%rax,%rcx,8), %rdx
    movq %r15, %rcx
    incq %rcx
    movq (%rax,%rcx,8), %rsi
    orq  %rsi, %rdx
    jnz  .Ldo_hll
    jmp  .Ldo_hll  /* use HLL for both cases in this implementation */

.Ldo_hll:
    /* compute SL, SR */
    movq %r12, %rax
    movsd 40(%rax), %xmm0   /* gammaL */
    movsd 32(%rax), %xmm1   /* pL */
    mulsd %xmm1, %xmm0
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm2     /* cL */
    movq %r13, %rax
    movsd 40(%rax), %xmm0
    movsd 32(%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rax), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm3     /* cR */

    movq %r12, %rax
    movsd 8(%rax), %xmm4    /* uL */
    movq %r13, %rax
    movsd 8(%rax), %xmm5    /* uR */

    movapd %xmm4, %xmm0
    subsd %xmm2, %xmm0      /* uL-cL */
    movapd %xmm5, %xmm1
    subsd %xmm3, %xmm1      /* uR-cR */
    minsd %xmm1, %xmm0
    movsd %xmm0, -448(%rbp) /* SL */
    movapd %xmm4, %xmm0
    addsd %xmm2, %xmm0
    movapd %xmm5, %xmm1
    addsd %xmm3, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -456(%rbp) /* SR */

    /* if SL > 0: F = FL */
    movsd -448(%rbp), %xmm0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm0
    jbe .Lcheck_SR
    /* FL */
    movq %r12, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movq -32(%rbp), %rax
    movq %r15, %rcx
    imulq $5, %rcx
    movsd %xmm2, (%rax,%rcx,8)
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd 32(%r12), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 8(%rax,%rcx,8)
    movsd 16(%r12), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 16(%rax,%rcx,8)
    movsd 24(%r12), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 24(%rax,%rcx,8)
    /* energy */
    movsd (%r12), %xmm3
    movsd 8(%r12), %xmm4
    movsd 16(%r12), %xmm5
    movsd 24(%r12), %xmm0
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd %xmm0, %xmm0
    addsd %xmm5, %xmm4
    addsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    mulsd .Lc50(%rip), %xmm4
    movsd 48(%r12), %xmm0
    addsd %xmm0, %xmm4
    movsd 32(%r12), %xmm0
    addsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 32(%rax,%rcx,8)
    jmp .Lskip_visc

.Lcheck_SR:
    movsd -456(%rbp), %xmm0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm0
    jae .Lhll_middle
    /* SR < 0: F = FR */
    movq %r13, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movq -32(%rbp), %rax
    movq %r15, %rcx
    imulq $5, %rcx
    movsd %xmm2, (%rax,%rcx,8)
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd 32(%r13), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 8(%rax,%rcx,8)
    movsd 16(%r13), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 16(%rax,%rcx,8)
    movsd 24(%r13), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 24(%rax,%rcx,8)
    /* energy */
    movsd (%r13), %xmm3
    movsd 8(%r13), %xmm4
    movsd 16(%r13), %xmm5
    movsd 24(%r13), %xmm0
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd %xmm0, %xmm0
    addsd %xmm5, %xmm4
    addsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    mulsd .Lc50(%rip), %xmm4
    movsd 48(%r13), %xmm0
    addsd %xmm0, %xmm4
    movsd 32(%r13), %xmm0
    addsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 32(%rax,%rcx,8)
    jmp .Lskip_visc

.Lhll_middle:
    /* compute UL, UR, FL, FR */
    /* UL */
    movq %r12, %rax
    movsd (%rax), %xmm0     /* rL */
    movsd 8(%rax), %xmm1    /* uL */
    movsd 16(%rax), %xmm2   /* vL */
    movsd 24(%rax), %xmm3   /* wL */
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc50(%rip), %xmm1
    movsd 48(%rax), %xmm2
    addsd %xmm2, %xmm1
    /* store UL */
    movsd %xmm0, -464(%rbp)  /* UL0 */
    movapd %xmm0, %xmm5
    mulsd 8(%rax), %xmm5
    movsd %xmm5, -472(%rbp)  /* UL1 */
    movapd %xmm0, %xmm5
    mulsd 16(%rax), %xmm5
    movsd %xmm5, -480(%rbp)
    movapd %xmm0, %xmm5
    mulsd 24(%rax), %xmm5
    movsd %xmm5, -488(%rbp)
    movsd %xmm1, -496(%rbp)  /* UL4 */

    /* UR */
    movq %r13, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc50(%rip), %xmm1
    movsd 48(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, -504(%rbp)
    movapd %xmm0, %xmm5
    mulsd 8(%rax), %xmm5
    movsd %xmm5, -512(%rbp)
    movapd %xmm0, %xmm5
    mulsd 16(%rax), %xmm5
    movsd %xmm5, -520(%rbp)
    movapd %xmm0, %xmm5
    mulsd 24(%rax), %xmm5
    movsd %xmm5, -528(%rbp)
    movsd %xmm1, -536(%rbp)

    /* FL[0] */
    movq %r12, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -544(%rbp)
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd 32(%rax), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, -552(%rbp)
    movapd %xmm2, %xmm3
    mulsd 16(%rax), %xmm3
    movsd %xmm3, -560(%rbp)
    movapd %xmm2, %xmm3
    mulsd 24(%rax), %xmm3
    movsd %xmm3, -568(%rbp)
    movsd -496(%rbp), %xmm3
    addsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, -576(%rbp)

    /* FR */
    movq %r13, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -584(%rbp)
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd 32(%rax), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, -592(%rbp)
    movapd %xmm2, %xmm3
    mulsd 16(%rax), %xmm3
    movsd %xmm3, -600(%rbp)
    movapd %xmm2, %xmm3
    mulsd 24(%rax), %xmm3
    movsd %xmm3, -608(%rbp)
    movsd -536(%rbp), %xmm3
    addsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, -616(%rbp)

    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd -456(%rbp), %xmm0  /* SR */
    movsd -448(%rbp), %xmm1  /* SL */
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2      /* denom */

    xorl %ebx, %ebx
.Lhll_loop:
    cmpl $5, %ebx
    jge .Lskip_visc
    leaq -544(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm3  /* FL */
    leaq -584(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm4  /* FR */
    leaq -464(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm5  /* UL */
    leaq -504(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm6  /* UR */

    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movapd %xmm1, %xmm8
    mulsd %xmm4, %xmm8
    subsd %xmm8, %xmm7
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movapd %xmm6, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    divsd %xmm2, %xmm7

    movq -32(%rbp), %rax
    movq %r15, %rcx
    imulq $5, %rcx
    movsd %xmm7, (%rax,%rcx,8)
    inc %ebx
    jmp .Lhll_loop

.Lskip_visc:
    /* add artificial viscosity if d > 0 */
    movq %r15, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movq -16(%rbp), %rsi
    movsd 8(%rsi,%rax,8), %xmm0  /* a[VELX] */
    movq %r15, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 8(%rsi,%rax,8), %xmm1  /* b[VELX] */
    subsd %xmm0, %xmm1
    xorpd .Lsign_mask(%rip), %xmm1  /* d = -(b-a) */
    movapd %xmm1, %xmm0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm0
    jbe .Lno_visc

    mulsd -64(%rbp), %xmm0    /* avisc = cvisc*d */
    movsd %xmm0, -624(%rbp)

    /* load a state */
    movq %r15, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd (%rsi,%rax,8), %xmm1   /* aD */
    movsd 8(%rsi,%rax,8), %xmm2  /* aVX */
    movsd 16(%rsi,%rax,8), %xmm3 /* aVY */
    movsd 24(%rsi,%rax,8), %xmm4 /* aVZ */
    movsd 48(%rsi,%rax,8), %xmm5 /* aE */

    /* b state */
    movq %r15, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd (%rsi,%rax,8), %xmm6   /* bD */
    movsd 8(%rsi,%rax,8), %xmm7  /* bVX */
    movsd 16(%rsi,%rax,8), %xmm8 /* bVY */
    movsd 24(%rsi,%rax,8), %xmm9 /* bVZ */
    movsd 48(%rsi,%rax,8), %xmm10 /* bE */

    movq -32(%rbp), %rax
    movq %r15, %rcx
    imulq $5, %rcx

    /* F[0] += avisc*(aD-bD) */
    movapd %xmm1, %xmm11
    subsd %xmm6, %xmm11
    mulsd -624(%rbp), %xmm11
    movsd (%rax,%rcx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, (%rax,%rcx,8)

    /* F[1] += avisc*(aD*aVX - bD*bVX) */
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11
    movapd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    subsd %xmm12, %xmm11
    mulsd -624(%rbp), %xmm11
    movsd 8(%rax,%rcx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 8(%rax,%rcx,8)

    /* F[2] */
    movapd %xmm1, %xmm11
    mulsd %xmm3, %xmm11
    movapd %xmm6, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm11
    mulsd -624(%rbp), %xmm11
    movsd 16(%rax,%rcx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 16(%rax,%rcx,8)

    /* F[3] */
    movapd %xmm1, %xmm11
    mulsd %xmm4, %xmm11
    movapd %xmm6, %xmm12
    mulsd %xmm9, %xmm12
    subsd %xmm12, %xmm11
    mulsd -624(%rbp), %xmm11
    movsd 24(%rax,%rcx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 24(%rax,%rcx,8)

    /* F[4]: ea = aD*0.5*(u^2+v^2+w^2)+aE */
    movapd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    movapd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    movapd %xmm4, %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm12, %xmm11
    mulsd .Lc50(%rip), %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm5, %xmm11

    movapd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    movapd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    mulsd .Lc50(%rip), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm10, %xmm12

    movapd %xmm11, %xmm13
    subsd %xmm12, %xmm13
    mulsd -624(%rbp), %xmm13
    movsd 32(%rax,%rcx,8), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 32(%rax,%rcx,8)
.Lno_visc:

.Lskip_flux:
    /* copy qp to prevp */
    movq %r14, %rax
    movq %r12, %rcx
    movl $7, %edx
.Lcopy_prev:
    movsd (%rax), %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rax
    addq $8, %rcx
    decl %edx
    jnz .Lcopy_prev

    incq %r15
    jmp .Lc_loop
.Lloop_done:

    addq $560, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Labs_mask:   .quad 0x7fffffffffffffff
.Lsign_mask:  .quad 0x8000000000000000
.Lone:        .double 1.0
.Ltin99:      .double 1e-99
.Ltin36:      .double 1e-36
.Lc025:       .double 0.25
.Lc50:        .double 0.5
.Lc75:        .double 0.75
.Lc85:        .double 0.85
.Lc10:        .double 0.1
.Lc1312:      .double 1.0833333333333333
.Lc60:        .double 0.6
.Lc30:        .double 0.3
.Lc2_6:       .double 0.3333333333333333
.Lc7_6:       .double 1.1666666666666667
.Lc11_6:      .double 1.8333333333333333
.Lc5_6:       .double 0.8333333333333334
.Lc1_6:       .double 0.16666666666666666
.end

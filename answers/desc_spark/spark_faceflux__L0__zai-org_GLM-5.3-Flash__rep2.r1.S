/* call-id: 563435 */
/* spark_faceflux - x86-64, GNU as, AT&T syntax, System V ABI.
   Scalar double SSE2 math only. No calls to outside functions.
   Fixed: flattening() loop now runs ii = c-1 .. c+1 (3 iterations). */

    .section .rodata
    .align 16
.Labsm:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lhalf:
    .double 0.5
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lquart:
    .double 0.25
.L1312:
    .double 1.08333333333333333
.Leps36:
    .double 1e-36
.Leps99:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.L025:
    .double 0.25
.Lw01:
    .double 0.1
.Lw06:
    .double 0.6
.Lw03:
    .double 0.3
.Lt36:                      /* 2/6 == 1/3 */
    .double 0.333333333333333333
.Lm16:                      /* -1/6 */
    .double -0.166666666666666667
.Lp56:                      /* 5/6 */
    .double 0.833333333333333333
.Lm76:                      /* -7/6 */
    .double -1.16666666666666667
.Le116:                     /* 11/6 */
    .double 1.83333333333333333

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function
spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $560, %rsp
    /* stack frame (rbp-relative):
       -48 tiny, -56 smalldens, -64 smallpres, -72 cvisc, -80 n
       prevp(v) = -136+8v, qm(v) = -192+8v, qp(v) = -248+8v
       riemann workspace: UL=-304, UR=-360, FL=-416, FR=-472, US=-528  */
    movsd %xmm0, -48(%rbp)          /* tiny      */
    movsd %xmm1, -56(%rbp)          /* smalldens */
    movsd %xmm2, -64(%rbp)          /* smallpres */
    movsd %xmm3, -72(%rbp)          /* cvisc     */
    mov  %rdi, -80(%rbp)            /* n         */
    mov  %rdx, %r13                 /* shock     */
    mov  %rcx, %r14                 /* hybrid    */
    mov  %r8,  %r15                 /* flux      */
    mov  %rsi, %r12                 /* q         */
    mov  $-1, %rbx                  /* c = -1    */
.Lmain:
    call .Lflatten                  /* xmm0 = flattening(q, c)          */
    lea  -248(%rbp), %r8            /* qp                               */
    lea  -192(%rbp), %r9            /* qm                               */
    call .Lreconstruct
    test %rbx, %rbx
    js   .Lprev
    /* hll flag = hybrid && (shock[c] || shock[c+1]) */
    mov  (%r13,%rbx,8), %rax
    or   8(%r13,%rbx,8), %rax
    setne %al
    movzbl %al, %edx
    and  %r14d, %edx
    /* F = flux + 5*c */
    mov  %rbx, %rcx
    imul $40, %rcx, %rcx
    add  %r15, %rcx
    lea  -136(%rbp), %rdi           /* L = prevp */
    lea  -192(%rbp), %rsi           /* R = qm    */
    call .Lriemann
    /* artificial viscosity update */
    lea  3(%rbx), %rax              /* a = &Q(c-1,0) */
    imul $56, %rax, %rax
    add  %r12, %rax
    lea  4(%rbx), %r10              /* b = &Q(c,0)   */
    imul $56, %r10, %r10
    add  %r12, %r10
    movsd 8(%rax), %xmm0            /* d = -(b.velx - a.velx) */
    movsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    maxsd .Lzero(%rip), %xmm2
    mulsd -72(%rbp), %xmm2          /* avisc = cvisc*max(d,0) */
    movsd (%rax), %xmm3             /* ea = a.dens*0.5*u2 + a.rhoe */
    mulsd .Lhalf(%rip), %xmm3
    movsd 8(%rax), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rax), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rax), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd 48(%rax), %xmm3
    movsd (%r10), %xmm6             /* eb = b.dens*0.5*u2 + b.rhoe */
    mulsd .Lhalf(%rip), %xmm6
    movsd 8(%r10), %xmm7
    mulsd %xmm7, %xmm7
    movsd 16(%r10), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd 24(%r10), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm6
    addsd 48(%r10), %xmm6
    mov  %rbx, %rcx
    imul $40, %rcx, %rcx
    add  %r15, %rcx
    movsd %xmm2, %xmm9                      /* F[0] += avisc*(a.d-b.d)   */
    movsd (%rax), %xmm10
    subsd (%r10), %xmm10
    mulsd %xmm9, %xmm10
    addsd (%rcx), %xmm10
    movsd %xmm10, (%rcx)
    movsd 8(%rax), %xmm10                   /* F[1] += avisc*(a.d*uax - b.d*ubx) */
    mulsd (%rax), %xmm10
    mulsd %xmm9, %xmm10
    movsd 8(%r10), %xmm11
    mulsd (%r10), %xmm11
    subsd %xmm11, %xmm10
    addsd 8(%rcx), %xmm10
    movsd %xmm10, 8(%rcx)
    movsd 16(%rax), %xmm10                  /* F[2] */
    mulsd (%rax), %xmm10
    mulsd %xmm9, %xmm10
    movsd 16(%r10), %xmm11
    mulsd (%r10), %xmm11
    subsd %xmm11, %xmm10
    addsd 16(%rcx), %xmm10
    movsd %xmm10, 16(%rcx)
    movsd 24(%rax), %xmm10                  /* F[3] */
    mulsd (%rax), %xmm10
    mulsd %xmm9, %xmm10
    movsd 24(%r10), %xmm11
    mulsd (%r10), %xmm11
    subsd %xmm11, %xmm10
    addsd 24(%rcx), %xmm10
    movsd %xmm10, 24(%rcx)
    movsd %xmm3, %xmm10                     /* F[4] += avisc*(ea-eb) */
    subsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    addsd 32(%rcx), %xmm10
    movsd %xmm10, 32(%rcx)
.Lprev:
    /* prevp = qp */
    movups -248(%rbp), %xmm0
    movups %xmm0, -136(%rbp)
    movups -232(%rbp), %xmm0
    movups %xmm0, -120(%rbp)
    movups -216(%rbp), %xmm0
    movups %xmm0, -104(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)
    add  $1, %rbx
    cmp  %rbx, -80(%rbp)
    jge  .Lmain
    add  $560, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

/* double flattening(q, i)
   in: %r12 = q, %rbx = i ; out: %xmm0 = min over ii = i-1..i+1       */
.Lflatten:
    movsd .Lone(%rip), %xmm7        /* m = 1.0 */
    lea  -1(%rbx), %r10             /* ii = i-1 */
    lea  1(%rbx), %r11              /* limit = i+1 (fixed loop bound) */
.Lfl:
    lea  5(%r10), %rax              /* &Q(ii+1,PRES) */
    imul $56, %rax, %rax
    movsd 32(%r12,%rax,1), %xmm0
    lea  3(%r10), %rax              /* &Q(ii-1,PRES) */
    imul $56, %rax, %rax
    movsd 32(%r12,%rax,1), %xmm1
    subsd %xmm1, %xmm0              /* dp */
    andpd .Labsm(%rip), %xmm0       /* ad */
    lea  6(%r10), %rax              /* &Q(ii+2,PRES) */
    imul $56, %rax, %rax
    movsd 32(%r12,%rax,1), %xmm1
    lea  2(%r10), %rax              /* &Q(ii-2,PRES) */
    imul $56, %rax, %rax
    movsd 32(%r12,%rax,1), %xmm2
    subsd %xmm2, %xmm1              /* dp2 */
    andpd .Labsm(%rip), %xmm1       /* ad2 */
    movsd .Leps99(%rip), %xmm2
    maxsd %xmm1, %xmm2              /* max(ad2, 1e-99) */
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4              /* beta */
    lea  4(%r10), %rax              /* &Q(ii,GAMC) */
    imul $56, %rax, %rax
    movsd 40(%r12,%rax,1), %xmm5
    movsd 32(%r12,%rax,1), %xmm6
    mulsd %xmm6, %xmm5              /* gamma*p */
    movsd %xmm0, %xmm3
    divsd %xmm5, %xmm3              /* z = ad/(gamma*p) */
    movsd .L085(%rip), %xmm5
    subsd %xmm4, %xmm5              /* 0.85 - beta */
    movsd .L085(%rip), %xmm6
    subsd .L075(%rip), %xmm6        /* 0.85 - 0.75 */
    divsd %xmm6, %xmm5              /* f */
    minsd .Lone(%rip), %xmm5
    maxsd .Lzero(%rip), %xmm5
    lea  5(%r10), %rax              /* Q(ii+1,VELX) */
    imul $56, %rax, %rax
    movsd 8(%r12,%rax,1), %xmm6
    lea  3(%r10), %rax              /* Q(ii-1,VELX) */
    imul $56, %rax, %rax
    movsd 8(%r12,%rax,1), %xmm1
    comisd %xmm1, %xmm6
    jnb  .Lfelse
    movsd .L075(%rip), %xmm1
    subsd %xmm3, %xmm1              /* 0.75 - z */
    movsd .L075(%rip), %xmm2
    subsd .L025(%rip), %xmm2        /* 0.75 - 0.25 */
    divsd %xmm2, %xmm1              /* fz */
    minsd .Lone(%rip), %xmm1
    maxsd %xmm1, %xmm5              /* f = max(f, fz) */
    jmp  .Lfdone
.Lfelse:
    movsd .Lone(%rip), %xmm5        /* f = 1.0 */
.Lfdone:
    minsd %xmm5, %xmm7              /* m = min(m, f) */
    add  $1, %r10
    cmp  %r11, %r10
    jle  .Lfl
    movaps %xmm7, %xmm0
    ret

/* reconstruct(q, i, f, qm, qp)
   in: %r12 = q, %rbx = i, %xmm0 = f, %r8 = qp base, %r9 = qm base
   clobbers rax, r10, r11, xmm0-xmm7, xmm14, xmm15                   */
.Lreconstruct:
    movsd %xmm0, %xmm14             /* f */
    movsd .Lone(%rip), %xmm15
    subsd %xmm0, %xmm15             /* 1 - f */
    lea  2(%rbx), %rax
    imul $56, %rax, %rax
    lea  (%r12,%rax,1), %r11        /* r11 -> &Q(i-2, v), +8 per v */
    xor  %r10d, %r10d               /* v = 0 */
.Lrv:
    /* b1 */
    movsd 56(%r11), %xmm7
    mulsd .Ltwo(%rip), %xmm7        /* 2*s1 */
    movsd (%r11), %xmm0
    subsd %xmm7, %xmm0              /* s0 - 2*s1 */
    movsd 112(%r11), %xmm1
    addsd %xmm1, %xmm0              /* t */
    mulsd .Ltwo(%rip), %xmm7        /* 4*s1 */
    movsd %xmm1, %xmm2
    mulsd .Lthree(%rip), %xmm2      /* 3*s2 */
    movsd (%r11), %xmm6
    subsd %xmm7, %xmm6              /* s0 - 4*s1 */
    addsd %xmm2, %xmm6              /* u */
    mulsd %xmm0, %xmm0
    mulsd .L1312(%rip), %xmm0
    mulsd %xmm6, %xmm6
    mulsd .Lquart(%rip), %xmm6
    addsd %xmm6, %xmm0
    movsd %xmm0, %xmm4              /* b1 */
    /* b2 */
    movsd 112(%r11), %xmm7
    mulsd .Ltwo(%rip), %xmm7        /* 2*s2 */
    movsd 56(%r11), %xmm0
    subsd %xmm7, %xmm0              /* s1 - 2*s2 */
    movsd 168(%r11), %xmm1
    addsd %xmm1, %xmm0              /* t */
    movsd 56(%r11), %xmm2
    subsd %xmm1, %xmm2              /* u = s1 - s3 */
    mulsd %xmm0, %xmm0
    mulsd .L1312(%rip), %xmm0
    mulsd %xmm2, %xmm2
    mulsd .Lquart(%rip), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm5              /* b2 */
    /* b3 */
    movsd 168(%r11), %xmm7
    mulsd .Ltwo(%rip), %xmm7        /* 2*s3 */
    movsd 112(%r11), %xmm0
    subsd %xmm7, %xmm0              /* s2 - 2*s3 */
    movsd 224(%r11), %xmm1
    addsd %xmm1, %xmm0              /* t */
    movsd 112(%r11), %xmm2
    mulsd .Lthree(%rip), %xmm2      /* 3*s2 */
    movsd 168(%r11), %xmm7
    mulsd .Lfour(%rip), %xmm7       /* 4*s3 */
    subsd %xmm7, %xmm2
    addsd %xmm1, %xmm2              /* u */
    mulsd %xmm0, %xmm0
    mulsd .L1312(%rip), %xmm0
    mulsd %xmm2, %xmm2
    mulsd .Lquart(%rip), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm6              /* b3 */
    /* tau and smoothness weights */
    movsd %xmm4, %xmm0
    subsd %xmm6, %xmm0
    andpd .Labsm(%rip), %xmm0       /* tau = |b1-b3| */
    movsd %xmm0, %xmm7
    movsd %xmm0, %xmm2
    movsd %xmm4, %xmm1
    addsd .Leps36(%rip), %xmm1
    divsd %xmm1, %xmm7
    addsd .Lone(%rip), %xmm7
    movsd %xmm7, %xmm4              /* b1 = 1 + tau/(b1+1e-36) */
    movsd %xmm5, %xmm1
    addsd .Leps36(%rip), %xmm1
    movsd %xmm2, %xmm7
    divsd %xmm1, %xmm7
    addsd .Lone(%rip), %xmm7
    movsd %xmm7, %xmm5              /* b2 */
    movsd %xmm6, %xmm1
    addsd .Leps36(%rip), %xmm1
    movsd %xmm2, %xmm7
    divsd %xmm1, %xmm7
    addsd .Lone(%rip), %xmm7
    movsd %xmm7, %xmm6              /* b3 */
    /* up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 */
    movsd %xmm4, %xmm1
    mulsd .Lw01(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd .Lw06(%rip), %xmm7
    movsd %xmm6, %xmm2
    mulsd .Lw03(%rip), %xmm2
    movsd %xmm1, %xmm3
    addsd %xmm7, %xmm3
    addsd %xmm2, %xmm3
    movsd .Lone(%rip), %xmm0
    divsd %xmm3, %xmm0              /* inv */
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm7
    mulsd %xmm0, %xmm2
    movsd (%r11), %xmm0             /* 2/6*s0 - 7/6*s1 + 11/6*s2 */
    mulsd .Lt36(%rip), %xmm0
    movsd 56(%r11), %xmm3
    mulsd .Lm76(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd 112(%r11), %xmm3
    mulsd .Le116(%rip), %xmm3
    addsd %xmm3, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm3
    movsd 56(%r11), %xmm0           /* -1/6*s1 + 5/6*s2 + 2/6*s3 */
    mulsd .Lm16(%rip), %xmm0
    movsd 112(%r11), %xmm1
    mulsd .Lp56(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 168(%r11), %xmm1
    mulsd .Lt36(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm3
    movsd 112(%r11), %xmm0          /* 2/6*s2 + 5/6*s3 - 1/6*s4 */
    mulsd .Lt36(%rip), %xmm0
    movsd 168(%r11), %xmm1
    mulsd .Lp56(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 224(%r11), %xmm1
    mulsd .Lm16(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm3
    mulsd %xmm14, %xmm3             /* f*up */
    movsd 112(%r11), %xmm0
    mulsd %xmm15, %xmm0             /* (1-f)*s2 */
    addsd %xmm0, %xmm3              /* up */
    movsd %xmm3, (%r8,%r10,8)       /* qp[v] = up (temp) */
    /* um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd %xmm4, %xmm1
    mulsd .Lw03(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd .Lw06(%rip), %xmm7
    movsd %xmm6, %xmm2
    mulsd .Lw01(%rip), %xmm2
    movsd %xmm1, %xmm3
    addsd %xmm7, %xmm3
    addsd %xmm2, %xmm3
    movsd .Lone(%rip), %xmm0
    divsd %xmm3, %xmm0
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm7
    mulsd %xmm0, %xmm2
    movsd (%r11), %xmm0             /* -1/6*s0 + 5/6*s1 + 2/6*s2 */
    mulsd .Lm16(%rip), %xmm0
    movsd 56(%r11), %xmm3
    mulsd .Lp56(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd 112(%r11), %xmm3
    mulsd .Lt36(%rip), %xmm3
    addsd %xmm3, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm3
    movsd 56(%r11), %xmm0           /* 2/6*s1 + 5/6*s2 - 1/6*s3 */
    mulsd .Lt36(%rip), %xmm0
    movsd 112(%r11), %xmm1
    mulsd .Lp56(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 168(%r11), %xmm1
    mulsd .Lm16(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm3
    movsd 112(%r11), %xmm0          /* 11/6*s2 - 7/6*s3 + 2/6*s4 */
    mulsd .Le116(%rip), %xmm0
    movsd 168(%r11), %xmm1
    mulsd .Lm76(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 224(%r11), %xmm1
    mulsd .Lt36(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm3
    mulsd %xmm14, %xmm3
    movsd 112(%r11), %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm0, %xmm3              /* um */
    /* limiter: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
    movsd 112(%r11), %xmm4          /* s2 */
    movsd (%r8,%r10,8), %xmm5       /* up */
    movsd %xmm5, %xmm6
    subsd %xmm4, %xmm6              /* up - s2 */
    movsd %xmm4, %xmm1
    subsd %xmm3, %xmm1              /* s2 - um */
    mulsd %xmm1, %xmm6
    comisd .Lzero(%rip), %xmm6
    ja   .Lnolim
    movsd %xmm4, %xmm3              /* um = s2 */
    movsd %xmm4, (%r8,%r10,8)       /* up = s2 */
.Lnolim:
    movsd %xmm3, (%r9,%r10,8)       /* qm[v] = um */
    add  $8, %r11
    add  $1, %r10
    cmp  $6, %r10
    jle  .Lrv
    /* positivity clamps */
    movsd -56(%rbp), %xmm1          /* smalldens */
    movsd (%r8), %xmm0              /* qp[DENS] */
    comisd %xmm1, %xmm0
    jnb  1f
    movsd %xmm1, (%r8)
1:
    movsd -64(%rbp), %xmm1          /* smallpres */
    movsd 32(%r8), %xmm0            /* qp[PRES] */
    comisd %xmm1, %xmm0
    jnb  2f
    movsd %xmm1, 32(%r8)
2:
    movsd -56(%rbp), %xmm1
    movsd (%r9), %xmm0              /* qm[DENS] */
    comisd %xmm1, %xmm0
    jnb  3f
    movsd %xmm1, (%r9)
3:
    movsd -64(%rbp), %xmm1
    movsd 32(%r9), %xmm0            /* qm[PRES] */
    comisd %xmm1, %xmm0
    jnb  4f
    movsd %xmm1, 32(%r9)
4:
    ret

/* riemann(L, R, hll, tiny -> kept in frame, F)
   in: %rdi = L, %rsi = R, %rdx = hll, %rcx = F, tiny at -48(%rbp)      */
.Lriemann:
    movsd (%rdi), %xmm0             /* rL */
    movsd 8(%rdi), %xmm1            /* uL */
    movsd 32(%rdi), %xmm2           /* pL */
    movsd (%rsi), %xmm3             /* rR */
    movsd 8(%rsi), %xmm4            /* uR */
    movsd 32(%rsi), %xmm5           /* pR */
    movsd -48(%rbp), %xmm6          /* tiny */
    comisd %xmm6, %xmm0
    jnb  .Lck2
    comisd .Lzero(%rip), %xmm0
    ja   .Lzflow
.Lck2:
    comisd %xmm6, %xmm3
    jnb  .Lck3
    comisd .Lzero(%rip), %xmm3
    ja   .Lzflow
.Lck3:
    comisd %xmm6, %xmm2
    jnb  .Lck4
    comisd .Lzero(%rip), %xmm2
    ja   .Lzflow
.Lck4:
    comisd %xmm6, %xmm5
    jnb  .Lckok
    comisd .Lzero(%rip), %xmm5
    ja   .Lzflow
.Lckok:
    movsd 40(%rdi), %xmm6           /* cL = sqrt(gL*pL/rL) */
    mulsd %xmm2, %xmm6
    divsd %xmm0, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 40(%rsi), %xmm7           /* cR = sqrt(gR*pR/rR) */
    mulsd %xmm5, %xmm7
    divsd %xmm3, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm1, %xmm8              /* SL = min(uL-cL, uR-cR) */
    subsd %xmm6, %xmm8
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    minsd %xmm9, %xmm8
    movsd %xmm1, %xmm9              /* SR = max(uL+cL, uR+cR) */
    addsd %xmm6, %xmm9
    movsd %xmm4, %xmm11
    addsd %xmm7, %xmm11
    maxsd %xmm11, %xmm9
    movsd %xmm0, -304(%rbp)         /* UL[0] = rL */
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -296(%rbp)         /* UL[1] = rL*uL */
    movsd 16(%rdi), %xmm7
    mulsd %xmm0, %xmm7
    movsd %xmm7, -288(%rbp)         /* UL[2] = rL*uyL */
    movsd 24(%rdi), %xmm7
    mulsd %xmm0, %xmm7
    movsd %xmm7, -280(%rbp)         /* UL[3] = rL*uzL */
    movsd %xmm1, %xmm7              /* u2L = uL^2 + uyL^2 + uzL^2 */
    mulsd %xmm7, %xmm7
    movsd 16(%rdi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm7
    movsd 24(%rdi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm7
    movsd %xmm0, %xmm12
    mulsd .Lhalf(%rip), %xmm12
    mulsd %xmm7, %xmm12
    addsd 48(%rdi), %xmm12
    movsd %xmm12, -272(%rbp)        /* UL[4] */
    movsd %xmm3, -360(%rbp)         /* UR[0] = rR */
    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm7, -352(%rbp)         /* UR[1] */
    movsd 16(%rsi), %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -344(%rbp)         /* UR[2] */
    movsd 24(%rsi), %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -336(%rbp)         /* UR[3] */
    movsd %xmm4, %xmm7              /* u2R */
    mulsd %xmm7, %xmm7
    movsd 16(%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm7
    movsd 24(%rsi), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm7
    movsd %xmm3, %xmm12
    mulsd .Lhalf(%rip), %xmm12
    mulsd %xmm7, %xmm12
    addsd 48(%rsi), %xmm12
    movsd %xmm12, -328(%rbp)        /* UR[4] */
    movsd -296(%rbp), %xmm6         /* FL[0] = rL*uL */
    movsd %xmm6, -416(%rbp)
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -408(%rbp)         /* FL[1] */
    movsd -416(%rbp), %xmm6
    movsd 16(%rdi), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -400(%rbp)         /* FL[2] */
    movsd -416(%rbp), %xmm6
    movsd 24(%rdi), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -392(%rbp)         /* FL[3] */
    movsd -272(%rbp), %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -384(%rbp)         /* FL[4] */
    movsd -352(%rbp), %xmm6         /* FR[0] = rR*uR */
    movsd %xmm6, -472(%rbp)
    mulsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, -464(%rbp)         /* FR[1] */
    movsd -472(%rbp), %xmm6
    movsd 16(%rsi), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -456(%rbp)         /* FR[2] */
    movsd -472(%rbp), %xmm6
    movsd 24(%rsi), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, -448(%rbp)         /* FR[3] */
    movsd -328(%rbp), %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -440(%rbp)         /* FR[4] */
    test %rdx, %rdx
    jnz  .Lhll
    /* HLLC */
    comisd .Lzero(%rip), %xmm8      /* SL >= 0 ? */
    jnb  .Lcpfl
    movsd %xmm9, %xmm10             /* SR - uR */
    subsd %xmm4, %xmm10
    movsd %xmm8, %xmm14             /* SL - uL */
    subsd %xmm1, %xmm14
    movsd %xmm3, %xmm15             /* rR*uR*(SR-uR) */
    mulsd %xmm4, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm0, %xmm12             /* rL*uL*(SL-uL) */
    mulsd %xmm1, %xmm12
    mulsd %xmm14, %xmm12
    subsd %xmm12, %xmm15
    addsd %xmm2, %xmm15
    subsd %xmm5, %xmm15
    movsd %xmm3, %xmm12             /* rR*(SR-uR) */
    mulsd %xmm10, %xmm12
    movsd %xmm0, %xmm13             /* rL*(SL-uL) */
    mulsd %xmm14, %xmm13
    subsd %xmm13, %xmm12
    divsd %xmm12, %xmm15            /* qs */
    movsd %xmm8, %xmm12             /* dL = SL - qs */
    subsd %xmm15, %xmm12
    movsd %xmm9, %xmm13             /* dR = SR - qs */
    subsd %xmm15, %xmm13
    movsd %xmm0, %xmm11             /* ps = rL*nL*(qs-uL) + pL */
    mulsd %xmm14, %xmm11
    movsd %xmm15, %xmm7
    subsd %xmm1, %xmm7
    mulsd %xmm7, %xmm11
    addsd %xmm2, %xmm11
    comisd .Lzero(%rip), %xmm15     /* qs >= 0 ? */
    jnb  .Lstl
    comisd .Lzero(%rip), %xmm9      /* SR >= 0 ? */
    jnb  .Lstr
    jmp  .Lcpfr
.Lstl:
    movsd -304(%rbp), %xmm7         /* US[0] = UL[0]*nL/dL */
    mulsd %xmm14, %xmm7
    divsd %xmm12, %xmm7
    movsd %xmm7, -528(%rbp)
    mulsd %xmm15, %xmm7
    movsd %xmm7, -520(%rbp)         /* US[1] = US[0]*qs */
    movsd -288(%rbp), %xmm7
    mulsd %xmm14, %xmm7
    divsd %xmm12, %xmm7
    movsd %xmm7, -512(%rbp)         /* US[2] */
    movsd -280(%rbp), %xmm7
    mulsd %xmm14, %xmm7
    divsd %xmm12, %xmm7
    movsd %xmm7, -504(%rbp)         /* US[3] */
    movsd -272(%rbp), %xmm10        /* US[4] part 1 */
    mulsd %xmm14, %xmm10
    divsd %xmm12, %xmm10
    movsd %xmm11, %xmm7             /* ps*qs */
    mulsd %xmm15, %xmm7
    movsd %xmm2, %xmm0              /* pL*uL */
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm7
    divsd %xmm12, %xmm7
    addsd %xmm7, %xmm10
    movsd %xmm10, -496(%rbp)        /* US[4] */
    movsd -528(%rbp), %xmm0         /* F0 = FL[0] + SL*(US[0]-UL[0]) */
    subsd -304(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    addsd -416(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -520(%rbp), %xmm0
    subsd -296(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    addsd -408(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -512(%rbp), %xmm0
    subsd -288(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    addsd -400(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -504(%rbp), %xmm0
    subsd -280(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    addsd -392(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -496(%rbp), %xmm0
    subsd -272(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    addsd -384(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp  .Lrdone
.Lstr:
    movsd -360(%rbp), %xmm7         /* US[0] = UR[0]*nR/dR */
    mulsd %xmm10, %xmm7
    divsd %xmm13, %xmm7
    movsd %xmm7, -528(%rbp)
    mulsd %xmm15, %xmm7
    movsd %xmm7, -520(%rbp)         /* US[1] = US[0]*qs */
    movsd -344(%rbp), %xmm7
    mulsd %xmm10, %xmm7
    divsd %xmm13, %xmm7
    movsd %xmm7, -512(%rbp)         /* US[2] */
    movsd -336(%rbp), %xmm7
    mulsd %xmm10, %xmm7
    divsd %xmm13, %xmm7
    movsd %xmm7, -504(%rbp)         /* US[3] */
    movsd -328(%rbp), %xmm14        /* US[4] part 1 */
    mulsd %xmm10, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm11, %xmm7             /* ps*qs */
    mulsd %xmm15, %xmm7
    movsd %xmm5, %xmm0              /* pR*uR */
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm7
    divsd %xmm13, %xmm7
    addsd %xmm7, %xmm14
    movsd %xmm14, -496(%rbp)        /* US[4] */
    movsd -528(%rbp), %xmm0         /* F0 = FR[0] + SR*(US[0]-UR[0]) */
    subsd -360(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    addsd -472(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -520(%rbp), %xmm0
    subsd -352(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    addsd -464(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -512(%rbp), %xmm0
    subsd -344(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    addsd -456(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -504(%rbp), %xmm0
    subsd -336(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    addsd -448(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -496(%rbp), %xmm0
    subsd -328(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    addsd -440(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp  .Lrdone
.Lhll:
    comisd .Lzero(%rip), %xmm8      /* SL > 0 ? */
    ja   .Lcpfl
    comisd .Lzero(%rip), %xmm9      /* SR < 0 ? */
    jb   .Lcpfr
    movsd %xmm9, %xmm10             /* SR*SL */
    mulsd %xmm8, %xmm10
    movsd %xmm9, %xmm11             /* SR - SL */
    subsd %xmm8, %xmm11
    xor  %r8d, %r8d
.Lhl:
    movsd -416(%rbp,%r8,8), %xmm0   /* FL[v] */
    mulsd %xmm9, %xmm0
    movsd -472(%rbp,%r8,8), %xmm1   /* FR[v] */
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd -360(%rbp,%r8,8), %xmm1   /* UR[v] */
    subsd -304(%rbp,%r8,8), %xmm1   /* - UL[v] */
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    add  $1, %r8
    cmp  $5, %r8
    jl   .Lhl
    jmp  .Lrdone
.Lcpfl:
    movups -416(%rbp), %xmm0
    movups %xmm0, (%rcx)
    movups -400(%rbp), %xmm0
    movups %xmm0, 16(%rcx)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp  .Lrdone
.Lcpfr:
    movups -472(%rbp), %xmm0
    movups %xmm0, (%rcx)
    movups -456(%rbp), %xmm0
    movups %xmm0, 16(%rcx)
    movsd -440(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
.Lrdone:
    ret
.Lzflow:
    pxor %xmm0, %xmm0
    movups %xmm0, (%rcx)
    movups %xmm0, 16(%rcx)
    movsd %xmm0, 32(%rcx)
    ret

    .size spark_faceflux, .-spark_faceflux

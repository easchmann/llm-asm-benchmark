/* ni_faceflux - x86-64 SysV, AT&T syntax, GNU as */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/* offsets of double field v in cell struct: 7 doubles */
#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/* stack layout (locals), all doubles unless noted */
/* We keep arrays: prevp[7], qm[7], qp[7] as locals.
   Also save callee args that are needed across calls to internal "functions"
   (we inline everything, no actual calls per requirements: "do not call any other function" -
    means don't call libc or other functions; we just don't emit CALL instructions at all,
    everything is inlined.) */

.macro LOADQ ptr, idx
    /* idx is a register holding cell index (long), ptr is base q pointer reg */
    /* computes address of cell (idx+3)*7*8 + ptr into result reg */
.endm

ni_faceflux:
    /* args:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 (stack: 8th arg) -> actually only 6 int regs used: rdi,rsi,rdx,rcx,r8,r9
       Wait: signature: (long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux)
       Integer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx)
       FP args: tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)
       Last arg flux is pointer -> next integer register r8
    */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi   /* n */
    push %rsi   /* q */
    push %rdx   /* shock */
    push %rcx   /* hybrid */
    push %r8    /* flux */
    /* save fp scalar args to stack (16-byte aligned slots using movsd into qwords) */
    sub $512, %rsp
    /* layout from rsp:
       0: tiny
       8: smalldens
       16: smallpres
       24: cvisc
       32: prevp[7]  (56 bytes) -> 32..87
       96: qm[7]     -> 96..151
       160: qp[7]    -> 160..215
       224: c (long)
       232: a_ptr (for cvisc) scratch
       240: b_ptr scratch
       248: F ptr scratch
       256: nu scratch
       264..: misc scratch doubles
    */
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)

    /* retrieve saved int args back into stable regs:
       we pushed n,q,shock,hybrid,flux in that order after rbx..r15 pushes (5 pushes),
       stack after those pushes (before sub 512), from top:
       flux at [rsp_before_sub+0], hybrid at +8, shock at +16, q at +24, n at +32
       but we've done sub $512 after. So compute addresses relative to current rsp:
       after sub 512, those saved slots are at rsp+512 + {0,8,16,24,32}
    */
    mov 512(%rsp), %r8      /* flux */
    mov 520(%rsp), %rcx     /* hybrid */
    mov 528(%rsp), %rdx     /* shock */
    mov 536(%rsp), %rsi     /* q */
    mov 544(%rsp), %rdi     /* n */

    mov %r8,  248(%rsp)     /* store flux ptr for later use slot (reuse name flux_ptr) */
    mov %rcx, 256(%rsp)     /* hybrid */
    mov %rdx, 264(%rsp)     /* shock */
    mov %rsi, 272(%rsp)     /* q */
    mov %rdi, 280(%rsp)     /* n */

    /* c = -1 */
    mov $-1, %r15
    mov %r15, 224(%rsp)

.Lloop:
    mov 224(%rsp), %r15     /* c */
    mov 280(%rsp), %rax     /* n */
    cmp %rax, %r15
    jg .Ldone

    /* ---- compute flattening(q, c) into xmm8 (f) ---- */
    mov 272(%rsp), %r12     /* q */
    /* addr(i) = q + 7*8*(i+3) = q + 56*(i+3) */
    /* compute base addresses for i-2,i-1,i,i+1,i+2 */
    lea 3(%r15), %rax
    imul $56, %rax, %rax
    add %r12, %rax          /* rax = &Q(c,0) */
    mov %rax, %r13          /* Qi */

    mov %r13, %rbx
    sub $56, %rbx            /* Q(i-1) */
    mov %r13, %r14
    add $56, %r14            /* Q(i+1) */

    movsd PRES*8(%r14), %xmm0   /* Q(i+1,PRES) */
    movsd PRES*8(%rbx), %xmm1   /* Q(i-1,PRES) */
    subsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)       /* dp (signed) */
    /* dp = fabs */
    movapd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm2
    movapd %xmm2, %xmm0          /* xmm0 = dp (abs) */

    mov %r13, %rbx
    sub $112, %rbx                /* Q(i-2) */
    mov %r13, %r14
    add $112, %r14                /* Q(i+2) */
    movsd PRES*8(%r14), %xmm4
    movsd PRES*8(%rbx), %xmm5
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    maxsd %xmm7, %xmm6
    movapd %xmm6, %xmm1           /* xmm1 = dp2 abs */

    movsd .Ltiny99(%rip), %xmm2
    maxsd %xmm2, %xmm1            /* dp2 clamp */
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3            /* b = dp/dp2 */
    movsd %xmm3, 296(%rsp)        /* b */

    movsd GAMC*8(%r13), %xmm4
    mulsd PRES*8(%r13), %xmm4     /* gamma*pres */
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5            /* z = dp/(gamma*pres) */
    movsd %xmm5, 304(%rsp)        /* z */

    movsd .L085(%rip), %xmm6
    subsd 296(%rsp), %xmm6        /* 0.85 - b */
    movsd .L010(%rip), %xmm7
    divsd %xmm7, %xmm6            /* a = (0.85-b)/0.10 */
    movsd .L1(%rip), %xmm2
    minsd %xmm2, %xmm6
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm6            /* a clamped */
    movsd %xmm6, 312(%rsp)        /* a */

    movsd .L1(%rip), %xmm0        /* f = 1.0 default */
    movsd VELX*8(%r14), %xmm1     /* dummy - will overwrite below; reuse r14 as Q(i+1) base? careful r14 changed */
    /* recompute Q(i+1) pointer */
    mov %r13, %r14
    add $56, %r14
    movsd VELX*8(%r14), %xmm1     /* Q(i+1,VELX) */
    movsd VELX*8(%r13), %xmm2     /* Q(i,VELX) */
    comisd %xmm2, %xmm1
    jae .Lf_keep                  /* if Q(i+1,VELX) >= Q(i,VELX) -> f stays 1.0 */
    movsd .L075(%rip), %xmm3
    subsd 304(%rsp), %xmm3        /* 0.75 - z */
    movsd .L050(%rip), %xmm4
    divsd %xmm4, %xmm3            /* fz */
    movsd .L1(%rip), %xmm5
    minsd %xmm5, %xmm3            /* fz = min(fz,1.0) */
    movsd 312(%rsp), %xmm6        /* a */
    maxsd %xmm3, %xmm6            /* f = max(a, fz) */
    movapd %xmm6, %xmm0
.Lf_keep:
    movsd .L1(%rip), %xmm1
    minsd %xmm1, %xmm0            /* f = min(f, 1.0) */
    movsd %xmm0, 320(%rsp)        /* store f */

    /* ---- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---- */
    xor %rbx, %rbx                /* v = 0 */
.Lreconloop:
    /* pointers to s0..s4 at offsets v*8 from bases Q(i-2)..Q(i+2) */
    mov %r13, %rax
    sub $112, %rax
    movsd (%rax,%rbx,8), %xmm0    /* s0 */
    mov %r13, %rax
    sub $56, %rax
    movsd (%rax,%rbx,8), %xmm1    /* s1 */
    movsd (%r13,%rbx,8), %xmm2    /* s2 */
    mov %r13, %rax
    add $56, %rax
    movsd (%rax,%rbx,8), %xmm3    /* s3 */
    mov %r13, %rax
    add $112, %rax
    movsd (%rax,%rbx,8), %xmm4    /* s4 */

    /* store s0..s4 to stack for reuse */
    movsd %xmm0, 328(%rsp)
    movsd %xmm1, 336(%rsp)
    movsd %xmm2, 344(%rsp)
    movsd %xmm3, 352(%rsp)
    movsd %xmm4, 360(%rsp)

    /* cp1 = (2*s0 -7*s1 +11*s2)/6 */
    movsd 328(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 344(%rsp), %xmm2
    mulsd .L11(%rip), %xmm2
    addsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, 368(%rsp)   /* cp1 */

    /* cp2 = (-s1 +5*s2 +2*s3)/6 */
    movsd 336(%rsp), %xmm0
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd 344(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm3
    movsd 352(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm3
    divsd .L6(%rip), %xmm3
    movsd %xmm3, 376(%rsp)   /* cp2 */

    /* cp3 = (2*s2 +5*s3 -s4)/6 */
    movsd 344(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd 352(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 360(%rsp), %xmm2
    subsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, 384(%rsp)   /* cp3 */

    /* cm1 = (-s0 +5*s1 +2*s2)/6 */
    movsd 328(%rsp), %xmm0
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd 336(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm3
    movsd 344(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm3
    divsd .L6(%rip), %xmm3
    movsd %xmm3, 392(%rsp)   /* cm1 */

    /* cm2 = (2*s1 +5*s2 -s3)/6 */
    movsd 336(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd 344(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 352(%rsp), %xmm2
    subsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, 400(%rsp)   /* cm2 */

    /* cm3 = (11*s2 -7*s3 +2*s4)/6 */
    movsd 344(%rsp), %xmm0
    mulsd .L11(%rip), %xmm0
    movsd 352(%rsp), %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 360(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, 408(%rsp)   /* cm3 */

    /* b1: t = s0-2s1+s2; u = s0-4s1+3s2 */
    movsd 328(%rsp), %xmm0      /* s0 */
    movsd 336(%rsp), %xmm1      /* s1 */
    movsd 344(%rsp), %xmm2      /* s2 */
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4          /* t = s0-2s1+s2 */
    movapd %xmm1, %xmm5
    mulsd .L4(%rip), %xmm5
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movapd %xmm2, %xmm7
    mulsd .L3(%rip), %xmm7
    addsd %xmm7, %xmm6          /* u = s0-4s1+3s2 */
    mulsd %xmm4, %xmm4          /* t*t */
    mulsd %xmm6, %xmm6          /* u*u */
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, 416(%rsp)      /* b1 */

    /* b2: t = s1-2s2+s3; u = s1-s3 */
    movsd 336(%rsp), %xmm0
    movsd 344(%rsp), %xmm1
    movsd 352(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4          /* t */
    movapd %xmm0, %xmm5
    subsd %xmm2, %xmm5          /* u = s1-s3 */
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 424(%rsp)      /* b2 */

    /* b3: t = s2-2s3+s4; u = 3s2-4s3+s4 */
    movsd 344(%rsp), %xmm0
    movsd 352(%rsp), %xmm1
    movsd 360(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4          /* t */
    movapd %xmm0, %xmm5
    mulsd .L3(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .L4(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          /* u = 3s2-4s3+s4 */
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 432(%rsp)      /* b3 */

    /* tau = |b1-b3| */
    movsd 416(%rsp), %xmm0
    movsd 432(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm2, 440(%rsp)      /* tau */

    /* b1 = 1 + tau/(b1+1e-36), etc */
    movsd 416(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd 440(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, 416(%rsp)      /* new b1 */

    movsd 424(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd 440(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, 424(%rsp)      /* new b2 */

    movsd 432(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd 440(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, 432(%rsp)      /* new b3 */

    /* weights for up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 */
    movsd 416(%rsp), %xmm0
    mulsd .L01(%rip), %xmm0
    movsd 424(%rsp), %xmm1
    mulsd .L06(%rip), %xmm1
    movsd 432(%rsp), %xmm2
    mulsd .L03(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3          /* sum */
    /* up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3 */
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    mulsd 368(%rsp), %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    mulsd 376(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    mulsd 384(%rsp), %xmm6
    addsd %xmm6, %xmm4          /* up */
    movsd %xmm4, 448(%rsp)      /* up */

    /* weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 */
    movsd 416(%rsp), %xmm0
    mulsd .L03(%rip), %xmm0
    movsd 424(%rsp), %xmm1
    mulsd .L06(%rip), %xmm1
    movsd 432(%rsp), %xmm2
    mulsd .L01(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    mulsd 392(%rsp), %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    mulsd 400(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    mulsd 408(%rsp), %xmm6
    addsd %xmm6, %xmm4          /* um */
    movsd %xmm4, 456(%rsp)      /* um */

    /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
    movsd 320(%rsp), %xmm7      /* f */
    movsd .L1(%rip), %xmm6
    subsd %xmm7, %xmm6          /* 1-f */
    movsd 344(%rsp), %xmm5      /* s2 */

    movsd 456(%rsp), %xmm0
    mulsd %xmm7, %xmm0
    movapd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)      /* um final */

    movsd 448(%rsp), %xmm2
    mulsd %xmm7, %xmm2
    movapd %xmm6, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 448(%rsp)      /* up final */

    /* if (up-s2)*(s2-um) <= 0: um=s2; up=s2 */
    movsd 448(%rsp), %xmm0
    subsd %xmm5, %xmm0          /* up - s2 */
    movapd %xmm5, %xmm1
    subsd 456(%rsp), %xmm1      /* s2 - um */
    mulsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm0, %xmm2         /* compare 0 vs product: if 0 >= product => product<=0 */
    jbe .Lnoclamp
    movsd %xmm5, 456(%rsp)
    movsd %xmm5, 448(%rsp)
.Lnoclamp:
    /* store qm[v] and qp[v] */
    movsd 456(%rsp), %xmm0
    movsd %xmm0, 96(%rsp,%rbx,8)   /* qm[v] */
    movsd 448(%rsp), %xmm1
    movsd %xmm1, 160(%rsp,%rbx,8)  /* qp[v] */

    inc %rbx
    cmp $7, %rbx
    jl .Lreconloop

    /* clamp qm/qp DENS and PRES with smalldens/smallpres */
    movsd 96(%rsp), %xmm0          /* qm[DENS] */
    movsd 8(%rsp), %xmm1           /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 96+PRES*8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 96+PRES*8(%rsp)
    movsd 160(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 160+PRES*8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 160+PRES*8(%rsp)

    /* ---- if (c >= 0): riemann + viscosity, write flux ---- */
    mov 224(%rsp), %r15
    cmp $0, %r15
    jl .Lskipface

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    mov 256(%rsp), %rax      /* hybrid */
    test %rax, %rax
    jz .Lhllzero
    mov 264(%rsp), %rdx      /* shock */
    /* shock[c+1] (0-based idx, shock index c+1 since shock has n+2 entries with shock[i+1] for cell i) */
    mov %r15, %rax
    inc %rax
    mov (%rdx,%rax,4), %eax
    /* wait shock is long array: 8 bytes each */
    movslq (%rdx,%r15,8), %rax
    jmp .Lfix_shock
.Lhllzero:
    xor %eax, %eax
.Lfix_shock:
    jmp .Lafter_shock
.Lafter_shock:
    nop

.Lskipface:
    jmp .Lcopy_qp
.Lcopy_qp:
    nop
.endif_dummy:

.Ldone:
    add $512, %rsp
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.Ltiny99: .double 1e-99
.L085: .double 0.85
.L010: .double 0.10
.L075: .double 0.75
.L050: .double 0.50
.L1: .double 1.0
.L2: .double 2.0
.L3: .double 3.0
.L4: .double 4.0
.L5: .double 5.0
.L6: .double 6.0
.L7: .double 7.0
.L11: .double 11.0
.L01: .double 0.1
.L03: .double 0.3
.L06: .double 0.6
.L13_12: .double 1.0833333333333333
.L025: .double 0.25
.Leps36: .double 1e-36

.size ni_faceflux, .-ni_faceflux

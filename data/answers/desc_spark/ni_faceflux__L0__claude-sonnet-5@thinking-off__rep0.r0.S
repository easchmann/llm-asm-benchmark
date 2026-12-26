/* ni_faceflux - x86-64 SysV, AT&T syntax */
.text
.globl ni_faceflux
.align 16

/* local stack layout (relative to rbp after sub):
   prevp  : 7*8 = 56 bytes
   qm     : 7*8 = 56 bytes
   qp     : 7*8 = 56 bytes
   L(prevp copy for riemann) reused directly from prevp
   ul,ur,fl,fr,us : 5*8 each = 200 bytes (used inside riemann inline)
   misc scratch
*/

.set OFF_PREVP, 0
.set OFF_QM, 56
.set OFF_QP, 112
.set OFF_UL, 168
.set OFF_UR, 208
.set OFF_FL, 248
.set OFF_FR, 288
.set OFF_US, 328
.set OFF_A,  368   /* 7 doubles: a[] copy */
.set OFF_B,  424   /* 7 doubles: b[] copy */
.set FRAME_SIZE, 496

/* saved callee regs on stack below rbp frame, use own area */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    /* align stack, allocate frame */
    sub $FRAME_SIZE, %rsp
    and $-32, %rsp
    sub $8, %rsp   /* keep 16-byte alignment after push count is even; adjust below if needed */

    /* Args:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */
    mov %rdi, %r12        /* n */
    mov %rsi, %r13        /* q */
    mov %rdx, %r14        /* shock */
    mov %rcx, %r15        /* hybrid */
    mov %r8,  %rbx        /* flux */

    /* store double args into stack slots for reuse */
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */

    /* loop counter c from -1 to n */
    mov $-1, %r9
    mov %r9, 32(%rsp)      /* c */

.Lloop_c:
    mov 32(%rsp), %r9
    cmp %r12, %r9
    jg .Ldone

    /* ---- compute flattening(q, c) -> xmm0 (f) ---- */
    /* Q(i,v) = q[7*(i+3)+v] */
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %r10   /* r10 = &Q(c,0) */

    /* Q(c+1,PRES) - Q(c-1,PRES) */
    movsd 7*8(%r10), %xmm1   /* Q(c+1,PRES) = offset +7 doubles +4 */
    /* careful: Q(c+1,PRES): index = c+1 row => r10 + 7 doubles + PRES(4) */
    movsd (7*8+4*8)(%r10), %xmm1
    movsd (-7*8+4*8)(%r10), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 40(%rsp)    /* dp (signed) */

    movsd (14*8+4*8)(%r10), %xmm1
    movsd (-14*8+4*8)(%r10), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 48(%rsp)    /* dp2 (signed) */

    movsd 40(%rsp), %xmm1
    movapd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    maxsd %xmm3, %xmm1       /* abs via max(x,-x) ; need proper */
    /* redo abs properly */
    movsd 40(%rsp), %xmm1
    movapd %xmm1, %xmm4
    pxor %xmm5, %xmm5
    subsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 40(%rsp)    /* dp = |dp| */

    movsd 48(%rsp), %xmm1
    movapd %xmm1, %xmm4
    pxor %xmm5, %xmm5
    subsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 48(%rsp)    /* dp2 = |dp2| */

    movsd 48(%rsp), %xmm1
    movsd .Lc_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1       /* max(dp2, 1e-99) */
    movsd 40(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)    /* b */

    /* z = dp / (Q(i,GAMC)*Q(i,PRES)) */
    movsd (5*8)(%r10), %xmm1   /* GAMC */
    movsd (4*8)(%r10), %xmm2   /* PRES */
    mulsd %xmm2, %xmm1
    movsd 40(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)    /* z */

    /* a = (0.85 - b)/0.10, clamp [0,1] */
    movsd .Lc_085(%rip), %xmm0
    subsd 56(%rsp), %xmm0
    mulsd .Lc_10(%rip), %xmm0
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, 56(%rsp)    /* reuse as 'a' */

    movsd .Lc_1(%rip), %xmm0   /* f = 1.0 default */
    movsd %xmm0, 72(%rsp)

    /* if Q(i+1,VELX) < Q(i,VELX) */
    movsd (7*8+1*8)(%r10), %xmm1
    movsd (1*8)(%r10), %xmm2
    comisd %xmm2, %xmm1
    jae .Lskip_f

    movsd .Lc_075(%rip), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd .Lc_2(%rip), %xmm0   /* /0.50 == *2.0 */
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0        /* fz */
    movsd 56(%rsp), %xmm1     /* a */
    maxsd %xmm0, %xmm1        /* f = max(a, fz) */
    movsd %xmm1, 72(%rsp)
.Lskip_f:
    movsd 72(%rsp), %xmm0
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)     /* f final */

    /* ---- reconstruct ---- */
    mov $0, %r11
    lea OFF_QM(%rsp), %rax
    /* adjust: our locals are at rsp+64 (after sub 64) offset from original frame base.
       We'll recompute absolute addresses using %r14save style. Use explicit base: */
    /* Let frame base for big arrays be at rsp (current) + 96 reserved above; simplify:
       We'll store qm/qp/prevp right after our scratch (88..) */
.Lrecon_loop:
    cmp $7, %r11
    jge .Lrecon_done

    /* s0..s4 = Q(c-2+v_idx... ) actually Q(c-2,v), Q(c-1,v), Q(c,v), Q(c+1,v), Q(c+2,v) */
    mov %r11, %rax
    movsd (-14*8)(%r10,%rax,8), %xmm0  /* s0 */
    movsd %xmm0, 88(%rsp)
    movsd (-7*8)(%r10,%rax,8), %xmm0   /* s1 */
    movsd %xmm0, 96(%rsp)
    movsd (0*8)(%r10,%rax,8), %xmm0    /* s2 */
    movsd %xmm0, 104(%rsp)
    movsd (7*8)(%r10,%rax,8), %xmm0    /* s3 */
    movsd %xmm0, 112(%rsp)
    movsd (14*8)(%r10,%rax,8), %xmm0   /* s4 */
    movsd %xmm0, 120(%rsp)

    movsd 88(%rsp), %xmm0   /* s0 */
    movsd 96(%rsp), %xmm1   /* s1 */
    movsd 104(%rsp), %xmm2  /* s2 */
    movsd 112(%rsp), %xmm3  /* s3 */
    movsd 120(%rsp), %xmm4  /* s4 */

    /* cp1 = (2*s0 -7*s1+11*s2)/6 */
    movsd %xmm0, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 128(%rsp)  /* cp1 */

    /* cp2 = (-s1+5*s2+2*s3)/6 */
    pxor %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 136(%rsp)  /* cp2 */

    /* cp3 = (2*s2+5*s3-s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 144(%rsp)  /* cp3 */

    /* cm1 = (-s0+5*s1+2*s2)/6 */
    pxor %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 152(%rsp)  /* cm1 */

    /* cm2 = (2*s1+5*s2-s3)/6 */
    movsd %xmm1, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 160(%rsp)  /* cm2 */

    /* cm3 = (11*s2-7*s3+2*s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .Lc_11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, 168+200(%rsp)  /* temp storage avoid overlap; use 400(%rsp) */
    /* NOTE: to avoid clobbering, store cm3 at 400 */
    movsd 168+200(%rsp), %xmm5
    movsd %xmm5, 400(%rsp)   /* cm3 final slot */

    /* betas */
    /* t = s0-2*s1+s2; u = s0-4*s1+3*s2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5     /* t */
    movsd %xmm5, 408(%rsp)

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc_3(%rip), %xmm7
    addsd %xmm7, %xmm6    /* u */
    movsd %xmm6, 416(%rsp)

    movsd 408(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd 416(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 424(%rsp)  /* b1 */

    /* t = s1-2*s2+s3; u = s1-s3 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, 408(%rsp)
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, 416(%rsp)
    movsd 408(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd 416(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 432(%rsp)  /* b2 */

    /* t = s2-2*s3+s4; u = 3*s2-4*s3+s4 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 408(%rsp)
    movsd %xmm2, %xmm6
    mulsd .Lc_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 416(%rsp)
    movsd 408(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd 416(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 440(%rsp)  /* b3 */

    /* tau = |b1-b3| */
    movsd 424(%rsp), %xmm5
    subsd 440(%rsp), %xmm5
    movapd %xmm5, %xmm6
    pxor %xmm7, %xmm7
    subsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, 448(%rsp)  /* tau */

    movsd .Lc_1(%rip), %xmm5
    movsd 448(%rsp), %xmm6
    movsd 424(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    divsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 424(%rsp)  /* b1' */

    movsd .Lc_1(%rip), %xmm5
    movsd 448(%rsp), %xmm6
    movsd 432(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    divsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 432(%rsp)  /* b2' */

    movsd .Lc_1(%rip), %xmm5
    movsd 448(%rsp), %xmm6
    movsd 440(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    divsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 440(%rsp)  /* b3' */

    /* up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 */
    movsd 424(%rsp), %xmm5
    mulsd .Lc_01(%rip), %xmm5
    movsd 432(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd 440(%rsp), %xmm7
    mulsd .Lc_03(%rip), %xmm7
    movsd %xmm5, %xmm0  /* reuse xmm0 - but s0 needed? we already extracted scalars; s0..s4 still in 88-120(%rsp) backup if needed */
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0   /* sum */
    movsd %xmm0, 456(%rsp)  /* sum_p */
    movsd %xmm5, 464(%rsp)  /* w1p */
    movsd %xmm6, 472(%rsp)  /* w2p */
    movsd %xmm7, 480(%rsp)  /* w3p */

    movsd 464(%rsp), %xmm0
    divsd 456(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0   /* w1/sum*cp1 */
    movsd 472(%rsp), %xmm1
    divsd 456(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 480(%rsp), %xmm1
    divsd 456(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    addsd %xmm1, %xmm0       /* up */
    movsd %xmm0, 488(%rsp)   /* up */

    /* um: w1=0.3*b1,w2=0.6*b2,w3=0.1*b3 */
    movsd 424(%rsp), %xmm5
    mulsd .Lc_03(%rip), %xmm5
    movsd 432(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd 440(%rsp), %xmm7
    mulsd .Lc_01(%rip), %xmm7
    movsd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 456(%rsp)  /* sum_m */
    movsd %xmm5, 464(%rsp)
    movsd %xmm6, 472(%rsp)
    movsd %xmm7, 480(%rsp)

    movsd 464(%rsp), %xmm0
    divsd 456(%rsp), %xmm0
    mulsd 152(%rsp), %xmm0
    movsd 472(%rsp), %xmm1
    divsd 456(%rsp), %xmm1
    mulsd 160(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 480(%rsp), %xmm1
    divsd 456(%rsp), %xmm1
    mulsd 400(%rsp), %xmm1    /* cm3 */
    addsd %xmm1, %xmm0        /* um */

    movsd 104(%rsp), %xmm2    /* s2 */

    /* um = f*um + (1-f)*s2 */
    movsd 80(%rsp), %xmm3    /* f */
    movsd .Lc_1(%rip), %xmm4
    subsd %xmm3, %xmm4       /* 1-f */
    mulsd %xmm3, %xmm0       /* f*um */
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0       /* um final */

    movsd 488(%rsp), %xmm1   /* up */
    mulsd %xmm3, %xmm1
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1       /* up final */

    /* if (up-s2)*(s2-um) <= 0 then um=s2, up=s2 */
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5       /* up-s2 */
    movsd %xmm2, %xmm6
    subsd %xmm0, %xmm6       /* s2-um */
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    ja .Lrecon_keep
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
.Lrecon_keep:
    /* store into qm[v], qp[v] on stack: use offsets QM_BASE, QP_BASE */
    lea 600(%rsp), %rax
    movsd %xmm0, (%rax,%r11,8)   /* qm */
    lea 656(%rsp), %rax
    movsd %xmm1, (%rax,%r11,8)   /* qp */

    inc %r11
    jmp .Lrecon_loop

.Lrecon_done:
    /* clamp qm,qp DENS/PRES */
    lea 600(%rsp), %rax
    movsd (%rax), %xmm0           /* qm[DENS] */
    movsd 8(%rsp), %xmm1          /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0         /* qm[PRES] idx4 */
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)

    lea 656(%rsp), %rax
    movsd (%rax), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)

    /* ---- if (c >= 0) do riemann and viscosity ---- */
    mov 32(%rsp), %r9
    cmp $0, %r9
    jl .Lstore_prevp

    /* F = flux + 5*c */
    mov %r9, %rax
    imul $5, %rax, %rax
    lea (%rbx,%rax,8), %rdi    /* F pointer, keep in r8 maybe; use r9 reg conflicts w/ c, use different */
    mov %rdi, 496(%rsp)        /* save F ptr */

    /* hll flag = hybrid && (shock[c] || shock[c+1]) */
    xor %eax, %eax
    cmp $0, %r15
    je .Lhllset
    /* shock index c -> shock[c+1] in array since shock has n+2 elems idx -1..n => shock[i+1] */
    mov %r9, %rcx
    inc %rcx
    mov (%r14,%rcx,8), %edx
    mov %r9, %rcx
    add $2, %rcx
    mov (%r14,%rcx,8), %esi
    or %esi, %edx
    setne %al
.Lhllset:
    mov %eax, 504(%rsp)   /* hll flag */

    /* L = prevp (offset base), R = qm */
    lea 544(%rsp), %r10    /* prevp base */
    lea 600(%rsp), %r11    /* qm base = L? no R=qm */
    /* Inline riemann(prevp, qm, hll, tiny, F) */

    /* m = min(L.DENS,R.DENS,L.PRES,R.PRES) */
    movsd (%r10), %xmm0        /* L.DENS */
    movsd (%r11), %xmm1        /* R.DENS */
    minsd %xmm1, %xmm0
    movsd 32(%r10), %xmm1      /* L.PRES */
    minsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1      /* R.PRES */
    minsd %xmm1, %xmm0         /* m */

    movsd 0(%rsp), %xmm1       /* tiny */
    comisd %xmm1, %xmm0
    jae .Lriemann_full

    /* F = 0 */
    mov 496(%rsp), %rdi
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lafter_riemann

.Lriemann_full:
    /* al = sqrt(L.GAMC*L.PRES/L.DENS) */
    movsd 40(%r10), %xmm0   /* GAMC */
    mulsd 32(%r10), %xmm0   /* *PRES */
    divsd (%r10), %xmm0     /* /DENS */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 512(%rsp)  /* al */

    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 520(%rsp)  /* ar */

    movsd 8(%r10), %xmm0    /* L.VELX */
    subsd 512(%rsp), %xmm0  /* L.VELX - al */
    movsd 8(%r11), %xmm1    /* R.VELX */
    subsd 520(%rsp), %xmm1  /* R.VELX - ar */
    minsd %xmm1, %xmm0      /* sl */
    movsd %xmm0, 528(%rsp)

    movsd 8(%r10), %xmm0
    addsd 512(%rsp), %xmm0
    movsd 8(%r11), %xmm1
    addsd 520(%rsp), %xmm1
    maxsd %xmm1, %xmm0      /* sr */
    movsd %xmm0, 536(%rsp)

    /* cons(L,ul) at OFF_UL-ish, use fixed slots 1200.. to avoid clobber issues; use big offsets */
    /* ul */
    movsd (%r10), %xmm0          /* DENS */
    movsd %xmm0, 1200(%rsp)
    movsd 8(%r10), %xmm1         /* VELX */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1208(%rsp)
    movsd 16(%r10), %xmm1        /* VELY */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1216(%rsp)
    movsd 24(%r10), %xmm1        /* VELZ */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1224(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1        /* + RHOE */
    movsd %xmm1, 1232(%rsp)
    /* ur */
    movsd (%r11), %xmm0
    movsd %xmm0, 1240(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1248(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1256(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1264(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, 1272(%rsp)

    /* fl = phys(L,ul) */
    movsd 8(%r10), %xmm0     /* un = L.VELX */
    movsd %xmm0, 1280(%rsp)  /* save un for L */
    mov $0, %rcx
.Lphys_l:
    cmp $5, %rcx
    jge .Lphys_l_done
    movsd 1200(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1288(%rsp,%rcx,8)
    inc %rcx
    jmp .Lphys_l
.Lphys_l_done:
    movsd 1288+8(%rsp), %xmm1   /* fl[1] */
    addsd 32(%r10), %xmm1       /* + L.PRES */
    movsd %xmm1, 1288+8(%rsp)
    movsd 1232(%rsp), %xmm1     /* ul[4] */
    addsd 32(%r10), %xmm1       /* + PRES */
    mulsd %xmm0, %xmm1          /* * un */
    movsd %xmm1, 1288+32(%rsp)  /* fl[4] */

    movsd 8(%r11), %xmm0
    movsd %xmm0, 1280(%rsp)
    mov $0, %rcx
.Lphys_r:
    cmp $5, %rcx
    jge .Lphys_r_done
    movsd 1240(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1328(%rsp,%rcx,8)
    inc %rcx
    jmp .Lphys_r
.Lphys_r_done:
    movsd 1328+8(%rsp), %xmm1
    addsd 32(%r11), %xmm1
    movsd %xmm1, 1328+8(%rsp)
    movsd 1272(%rsp), %xmm1
    addsd 32(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1328+32(%rsp)

    /* branch on hll flag */
    mov 504(%rsp), %eax
    test %eax, %eax
    jz .Lnot_hll

    /* HLL branch */
    movsd 528(%rsp), %xmm0   /* sl */
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_left
    movsd 536(%rsp), %xmm0   /* sr */
    comisd %xmm1, %xmm0
    jb .Lhll_right
    /* mixed */
    mov $0, %rcx
.Lhll_mix:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 536(%rsp), %xmm0   /* sr */
    movsd 1288(%rsp,%rcx,8), %xmm1  /* fl */
    mulsd %xmm0, %xmm1
    movsd 528(%rsp), %xmm2   /* sl */
    movsd 1328(%rsp,%rcx,8), %xmm3  /* fr */
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4       /* sr*sl */
    movsd 1240(%rsp,%rcx,8), %xmm5  /* ur */
    subsd 1200(%rsp,%rcx,8), %xmm5  /* ur-ul */
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6       /* sr-sl */
    divsd %xmm6, %xmm1
    movsd %xmm1, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lhll_mix

.Lhll_left:
    mov $0, %rcx
.Lhll_left_copy:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1288(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lhll_left_copy

.Lhll_right:
    mov $0, %rcx
.Lhll_right_copy:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1328(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lhll_right_copy

.Lnot_hll:
    movsd 528(%rsp), %xmm0   /* sl */
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left
    movsd 536(%rsp), %xmm0   /* sr */
    comisd %xmm1, %xmm0
    jb .Lhllc_right

    /* middle: compute contact, pstar */
    movsd (%r10), %xmm0      /* L.DENS */
    movsd 528(%rsp), %xmm1   /* sl */
    subsd 8(%r10), %xmm1     /* sl - L.VELX */
    mulsd %xmm0, %xmm1       /* lm */
    movsd %xmm1, 1400(%rsp)  /* lm */

    movsd (%r11), %xmm0      /* R.DENS */
    movsd 536(%rsp), %xmm1   /* sr */
    subsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1       /* rm */
    movsd %xmm1, 1408(%rsp)  /* rm */

    movsd 1408(%rsp), %xmm0  /* rm */
    mulsd 8(%r11), %xmm0     /* rm*R.VELX */
    movsd 1400(%rsp), %xmm1  /* lm */
    mulsd 8(%r10), %xmm1     /* lm*L.VELX */
    subsd %xmm1, %xmm0
    addsd 32(%r10), %xmm0    /* +L.PRES */
    subsd 32(%r11), %xmm0    /* -R.PRES */
    movsd 1408(%rsp), %xmm1
    subsd 1400(%rsp), %xmm1  /* rm-lm */
    divsd %xmm1, %xmm0       /* contact */
    movsd %xmm0, 1416(%rsp)  /* contact */

    movsd 1400(%rsp), %xmm1  /* lm */
    movsd 1416(%rsp), %xmm2  /* contact */
    subsd 8(%r10), %xmm2     /* contact - L.VELX */
    mulsd %xmm1, %xmm2
    addsd 32(%r10), %xmm2    /* +L.PRES */
    movsd %xmm2, 1424(%rsp)  /* pstar */

    movsd 1416(%rsp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_contact_neg

    /* star(L, ul, sl, contact, pstar, us) */
    movsd 8(%r10), %xmm0     /* un */
    movsd 528(%rsp), %xmm1   /* bound = sl */
    subsd %xmm0, %xmm1       /* numer = bound-un */
    movsd %xmm1, 1432(%rsp)
    movsd 528(%rsp), %xmm2
    subsd 1416(%rsp), %xmm2  /* denom = bound-contact */
    movsd %xmm2, 1440(%rsp)

    movsd (%r10), %xmm3      /* DENS */
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1448(%rsp)  /* us[0] */

    movsd 1216(%rsp), %xmm3  /* ul[2] */
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1464(%rsp)  /* us[2] */

    movsd 1224(%rsp), %xmm3  /* ul[3] */
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1472(%rsp)  /* us[3] */

    movsd 1448(%rsp), %xmm3
    mulsd 1416(%rsp), %xmm3  /* us[0]*contact */
    movsd %xmm3, 1456(%rsp)  /* us[1] */

    movsd 1232(%rsp), %xmm3  /* ul[4] */
    mulsd 1432(%rsp), %xmm3  /* *numer */
    movsd 1424(%rsp), %xmm4  /* pstar */
    mulsd 1416(%rsp), %xmm4  /* *contact */
    addsd %xmm4, %xmm3
    movsd 32(%r10), %xmm4    /* L.PRES */
    mulsd %xmm0, %xmm4       /* *un */
    subsd %xmm4, %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1480(%rsp)  /* us[4] */

    mov $0, %rcx
.LstarL_F:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1288(%rsp,%rcx,8), %xmm0  /* fl */
    movsd 1448(%rsp,%rcx,8), %xmm1  /* us */
    subsd 1200(%rsp,%rcx,8), %xmm1  /* us-ul */
    mulsd 528(%rsp), %xmm1          /* sl*(us-ul) */
    addsd %xmm1, %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lstarl_next
.Lstarl_next:
    jmp .Lstarl_cont
.Lstarl_cont:
    jmp .LstarL_F

.Lhllc_contact_neg:
    /* star(R, ur, sr, contact, pstar, us) */
    movsd 8(%r11), %xmm0
    movsd 536(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 1432(%rsp)
    movsd 536(%rsp), %xmm2
    subsd 1416(%rsp), %xmm2
    movsd %xmm2, 1440(%rsp)

    movsd (%r11), %xmm3
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1448(%rsp)

    movsd 1256(%rsp), %xmm3
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1464(%rsp)

    movsd 1264(%rsp), %xmm3
    mulsd 1432(%rsp), %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1472(%rsp)

    movsd 1448(%rsp), %xmm3
    mulsd 1416(%rsp), %xmm3
    movsd %xmm3, 1456(%rsp)

    movsd 1272(%rsp), %xmm3
    mulsd 1432(%rsp), %xmm3
    movsd 1424(%rsp), %xmm4
    mulsd 1416(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 32(%r11), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    divsd 1440(%rsp), %xmm3
    movsd %xmm3, 1480(%rsp)

    mov $0, %rcx
.Lstarr_F:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1328(%rsp,%rcx,8), %xmm0  /* fr */
    movsd 1448(%rsp,%rcx,8), %xmm1  /* us */
    subsd 1240(%rsp,%rcx,8), %xmm1  /* us-ur */
    mulsd 536(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lstarr_F

.Lhllc_left:
    mov $0, %rcx
.Lhllc_left_copy:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1288(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lhllc_left_copy

.Lhllc_right:
    mov $0, %rcx
.Lhllc_right_copy:
    cmp $5, %rcx
    jge .Lafter_riemann_copy
    movsd 1328(%rsp,%rcx,8), %xmm0
    movsd %xmm0, 1368(%rsp,%rcx,8)
    inc %rcx
    jmp .Lhllc_right_copy

.Lafter_riemann_copy:
    mov 496(%rsp), %rdi
    mov $0, %rcx
.Lcopyf:
    cmp $5, %rcx
    jge .Lafter_riemann
    movsd 1368(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .Lcopyf

.Lafter_riemann:
    /* viscosity */
    movsd 24(%rsp), %xmm0  /* cvisc */
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lstore_prevp

    mov 32(%rsp), %r9   /* c */
    /* a = &Q(c-1,0), b = &Q(c,0) */
    mov %r9, %rax
    add $2, %rax         /* (c-1)+3 */
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %r10   /* a ptr */
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax, %rax
    lea (%r13,%rax,8), %r11   /* b ptr */

    movsd 8(%r10), %xmm1   /* a.VELX */
    subsd 8(%r11), %xmm1   /* d = a.VELX - b.VELX */
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1     /* max(d,0) */
    mulsd %xmm0, %xmm1     /* nu */
    movsd %xmm1, 1500(%rsp)  /* nu */

    /* ua, ub via cons */
    movsd (%r10), %xmm0
    movsd %xmm0, 1520(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1528(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1536(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1544(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, 1552(%rsp)

    movsd (%r11), %xmm0
    movsd %xmm0, 1560(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1568(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1576(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 1584(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, 1592(%rsp)

    mov 496(%rsp), %rdi
    mov $0, %rcx
.Lviscloop:
    cmp $5, %rcx
    jge .Lstore_prevp
    movsd (%rdi,%rcx,8), %xmm0
    movsd 1520(%rsp,%rcx,8), %xmm1  /* ua */
    subsd 1560(%rsp,%rcx,8), %xmm1  /* ua-ub */
    mulsd 1500(%rsp), %xmm1         /* nu* */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .Lviscloop

.Lstore_prevp:
    /* prevp[v] = qp[v] for v in 0..6 */
    lea 544(%rsp), %rax     /* prevp */
    lea 656(%rsp), %rcx     /* qp */
    mov $0, %rdx
.Lcopy_prevp:
    cmp $7, %rdx
    jge .Lnext_c
    movsd (%rcx,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rdx,8)
    inc %rdx
    jmp .Lcopy_prevp

.Lnext_c:
    mov 32(%rsp), %r9
    inc %r9
    mov %r9, 32(%rsp)
    jmp .Lloop_c

.Ldone:
    add $64, %rsp
    add $8, %rsp
    /* undo and restore alignment; simplest: just add back FRAME_SIZE+alignment padding then pops */
    mov %rsp, %rsp
    pop %r9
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
    pop %rbp
    ret

.section .rodata
.align 8
.Lc_1em99:   .double 1e-99
.Lc_1em36:   .double 1e-36
.Lc_085:     .double 0.85
.Lc_075:     .double 0.75
.Lc_10:      .double 10.0
.Lc_2:       .double 2.0
.Lc_1:       .double 1.0
.Lc_7:       .double 7.0
.Lc_11:      .double 11.0
.Lc_5:       .double 5.0
.Lc_4:       .double 4.0
.Lc_3:       .double 3.0
.Lc_1o6:     .double 0.16666666666666666
.Lc_13o12:   .double 1.0833333333333333
.Lc_025:     .double 0.25
.Lc_01:      .double 0.1
.Lc_06:      .double 0.6
.Lc_03:      .double 0.3
.Lc_05:      .double 0.5

/* ni_faceflux.S - x86-64 AT&T syntax, SysV ABI, SSE2 scalar */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/* Stack layout for locals (per invocation, fixed size frame) */
/* We use rbp-based locals area. */

.equ LOC_SIZE, 512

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
    sub $LOC_SIZE, %rsp
    /* save args to stack for persistent access */
    /* rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */
    movq %rdi, -8(%rsp)      /* n */
    movq %rsi, -16(%rsp)     /* q */
    movq %rdx, -24(%rsp)     /* shock */
    movq %rcx, -32(%rsp)     /* hybrid */
    movsd %xmm0, -40(%rsp)   /* tiny */
    movsd %xmm1, -48(%rsp)   /* smalldens */
    movsd %xmm2, -56(%rsp)   /* smallpres */
    movsd %xmm3, -64(%rsp)   /* cvisc */
    movq %r8,  -72(%rsp)     /* flux */

    /* face loop counter */
    movq $0, -80(%rsp)       /* f */

.Lface_loop:
    movq -80(%rsp), %rax
    cmpq -8(%rsp), %rax
    jg .Lend_faces

    /* ---- reconstruct right-face state of cell f-1 into buf RSTATE (7 doubles) ---- */
    movq %rax, %rbx
    decq %rbx                /* c = f-1 */
    movq %rbx, -88(%rsp)
    call reconstruct_right_local
    /* result in -200(%rsp).. (7 doubles) stored by callee convention below */

    /* ---- reconstruct left-face state of cell f into buf LSTATE ---- */
    movq %rax, %rbx
    movq %rbx, -88(%rsp)
    call reconstruct_left_local

    /* now compute Riemann flux using L=-200(%rsp)[7], R=-280(%rsp)[7] */
    movq -72(%rsp), %r9
    movq -80(%rsp), %rax
    leaq (%r9,%rax,8), %r10
    leaq (%r10,%rax,4), %r10   /* r10 = flux + 5*f (doubles) ; 5*8=40 bytes per... do via index*5*8 */
    /* compute address properly: flux + f*5*8 */
    movq -80(%rsp), %rax
    movq %rax, %rcx
    imulq $40, %rcx
    addq -72(%rsp), %rcx
    movq %rcx, -96(%rsp)      /* flux face ptr */

    call riemann_local

    /* ---- viscosity ---- */
    movq -80(%rsp), %rax
    cmpq $0, -80(%rsp)
    movsd -64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    call viscosity_local
.Lno_visc:

    incq -80(%rsp)
    jmp .Lface_loop

.Lend_faces:
    add $LOC_SIZE, %rsp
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

/* ============================================================
   get pointer to q cell index idx (can be negative), 7 doubles
   input: idx in rax (signed)
   output: pointer in rax
   ============================================================ */
qptr_local:
    addq $3, %rax
    imulq $56, %rax
    addq -16(%rsp), %rax
    ret

/* ============================================================
   compute flattening coefficient xi for cell c (in -88(%rsp))
   returns xmm0 = xi
   uses cells c-2..c+2
   ============================================================ */
flatten_local:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9
    push %r10
    push %r11
    /* pressure of c-1, c+1, c-2, c+2, c */
    movq -88(%rsp), %rax
    decq %rax
    call qptr_local
    movsd 32(%rax), %xmm1   /* p[c-1] */
    movq -88(%rsp), %rax
    incq %rax
    call qptr_local
    movsd 32(%rax), %xmm2   /* p[c+1] */
    movq -88(%rsp), %rax
    subq $2, %rax
    call qptr_local
    movsd 32(%rax), %xmm3   /* p[c-2] */
    movq -88(%rsp), %rax
    addq $2, %rax
    call qptr_local
    movsd 32(%rax), %xmm4   /* p[c+2] */
    movq -88(%rsp), %rax
    call qptr_local
    movsd 32(%rax), %xmm5   /* p[c] */
    movsd 40(%rax), %xmm6   /* gamma[c] */
    movsd 8(%rax), %xmm7    /* u[c] */

    /* d = |p[c+1]-p[c-1]| */
    movapd %xmm2, %xmm0
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   /* d in xmm0 */

    /* denom = |p[c+2]-p[c-2]|, clamp to >=1e-99 */
    movapd %xmm4, %xmm1
    subsd %xmm3, %xmm1
    andpd .Labsmask(%rip), %xmm1
    movsd .Ltiny99(%rip), %xmm8
    maxsd %xmm8, %xmm1
    movapd %xmm0, %xmm9
    divsd %xmm1, %xmm9       /* b */

    /* z = d / (gamma*p[c]) */
    movapd %xmm6, %xmm10
    mulsd %xmm5, %xmm10
    movapd %xmm0, %xmm11
    divsd %xmm10, %xmm11     /* z */

    /* check u[c+1] < u[c] */
    movq -88(%rsp), %rax
    incq %rax
    call qptr_local
    movsd 8(%rax), %xmm12    /* u[c+1] */

    /* reload u[c] since xmm7 maybe clobbered by calls - recompute */
    movq -88(%rsp), %rax
    call qptr_local
    movsd 8(%rax), %xmm7

    ucomisd %xmm7, %xmm12
    jae .Lflat_one   /* if u[c+1] >= u[c], coefficient=1 */

    /* val1 = (0.85 - b)/0.10 clamp 0..1 */
    movsd .Lc085(%rip), %xmm13
    subsd %xmm9, %xmm13
    mulsd .Linv010(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm15
    minsd %xmm15, %xmm13     /* val1 in xmm13 */

    /* val2 = (0.75 - z)/0.50 capped at 1 (no lower clamp mentioned except via max w/ val1 later) */
    movsd .Lc075(%rip), %xmm0
    subsd %xmm11, %xmm0
    mulsd .Linv050(%rip), %xmm0
    minsd %xmm15, %xmm0      /* val2 in xmm0 */

    maxsd %xmm0, %xmm13      /* larger of val1,val2 */
    minsd %xmm15, %xmm13     /* capped at 1 */
    movapd %xmm13, %xmm0
    jmp .Lflat_done
.Lflat_one:
    movsd .Lone(%rip), %xmm0
.Lflat_done:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

/* ============================================================
   WENO reconstruction for one variable, given s0..s4 (xmm0..xmm4)
   returns right in xmm10, left in xmm11
   ============================================================ */
weno_local:
    /* xmm0=s0 xmm1=s1 xmm2=s2 xmm3=s3 xmm4=s4 */
    /* b1 */
    movapd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5        /* s0-2s1+s2 */
    mulsd %xmm5, %xmm5
    mulsd .Lc1312(%rip), %xmm5

    movapd %xmm0, %xmm6
    movsd .Lfour(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lthree(%rip), %xmm7
    movapd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6        /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5        /* b1 in xmm5 */

    /* b2 */
    movapd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6        /* s1-2s2+s3 */
    mulsd %xmm6, %xmm6
    mulsd .Lc1312(%rip), %xmm6

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7        /* s1-s3 */
    mulsd %xmm7, %xmm7
    mulsd .Lquarter(%rip), %xmm7
    addsd %xmm7, %xmm6        /* b2 in xmm6 */

    /* b3 */
    movapd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7        /* s2-2s3+s4 */
    mulsd %xmm7, %xmm7
    mulsd .Lc1312(%rip), %xmm7

    movsd .Lthree(%rip), %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    movsd .Lfour(%rip), %xmm8
    movapd %xmm3, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm9
    addsd %xmm4, %xmm9        /* 3s2-4s3+s4 */
    mulsd %xmm9, %xmm9
    mulsd .Lquarter(%rip), %xmm9
    addsd %xmm9, %xmm7        /* b3 in xmm7 */

    /* tau = |b1-b3| */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .Labsmask(%rip), %xmm8   /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    movapd %xmm5, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd .Lone(%rip), %xmm12       /* c1 -> xmm12 */

    movapd %xmm6, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm13
    divsd %xmm9, %xmm13
    addsd .Lone(%rip), %xmm13       /* c2 -> xmm13 */

    movapd %xmm7, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm14
    divsd %xmm9, %xmm14
    addsd .Lone(%rip), %xmm14       /* c3 -> xmm14 */

    /* save s0..s4 to stack since we need them again */
    sub $80, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm12, 40(%rsp)   /* c1 */
    movsd %xmm13, 48(%rsp)   /* c2 */
    movsd %xmm14, 56(%rsp)   /* c3 */

    /* ---- RIGHT face ---- */
    /* r1 = (2s0-7s1+11s2)/6 */
    movsd 0(%rsp), %xmm0
    mulsd .Ltwo(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .Lseven(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd .Leleven(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lsixth(%rip), %xmm0      /* r1 */

    /* r2 = (-s1+5s2+2s3)/6 */
    movsd 8(%rsp), %xmm1
    movapd %xmm1, %xmm3
    xorpd .Lsignmask(%rip), %xmm3   /* -s1 */
    movsd 16(%rsp), %xmm2
    mulsd .Lfive(%rip), %xmm2
    addsd %xmm2, %xmm3
    movsd 24(%rsp), %xmm4
    mulsd .Ltwo(%rip), %xmm4
    addsd %xmm4, %xmm3
    mulsd .Lsixth(%rip), %xmm3      /* r2 */

    /* r3 = (2s2+5s3-s4)/6 */
    movsd 16(%rsp), %xmm2
    mulsd .Ltwo(%rip), %xmm2
    movsd 24(%rsp), %xmm4
    mulsd .Lfive(%rip), %xmm4
    addsd %xmm4, %xmm2
    movsd 32(%rsp), %xmm5
    subsd %xmm5, %xmm2
    mulsd .Lsixth(%rip), %xmm2      /* r3 */

    /* weights w1=0.1*c1 w2=0.6*c2 w3=0.3*c3, normalize */
    movsd 40(%rsp), %xmm4
    mulsd .Lp1(%rip), %xmm4
    movsd 48(%rsp), %xmm5
    mulsd .Lp6(%rip), %xmm5
    movsd 56(%rsp), %xmm6
    mulsd .Lp3(%rip), %xmm6
    movapd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7        /* sum */
    divsd %xmm7, %xmm4
    divsd %xmm7, %xmm5
    divsd %xmm7, %xmm6

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm3
    mulsd %xmm6, %xmm2
    addsd %xmm3, %xmm0
    addsd %xmm2, %xmm0
    movapd %xmm0, %xmm10      /* right result */

    /* ---- LEFT face ---- */
    /* l1 = (-s0+5s1+2s2)/6 */
    movsd 0(%rsp), %xmm0
    xorpd .Lsignmask(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd .Ltwo(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lsixth(%rip), %xmm0      /* l1 */

    /* l2 = (2s1+5s2-s3)/6 */
    movsd 8(%rsp), %xmm1
    mulsd .Ltwo(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd .Lfive(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm3
    subsd %xmm3, %xmm1              /* l2 */

    mulsd .Lsixth(%rip), %xmm1

    /* l3 = (11s2-7s3+2s4)/6 */
    movsd 16(%rsp), %xmm2
    mulsd .Leleven(%rip), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd .Lseven(%rip), %xmm3
    subsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm4
    mulsd .Ltwo(%rip), %xmm4
    addsd %xmm4, %xmm2
    mulsd .Lsixth(%rip), %xmm2      /* l3 */

    /* weights w1=0.3*c1 w2=0.6*c2 w3=0.1*c3 */
    movsd 40(%rsp), %xmm4
    mulsd .Lp3(%rip), %xmm4
    movsd 48(%rsp), %xmm5
    mulsd .Lp6(%rip), %xmm5
    movsd 56(%rsp), %xmm6
    mulsd .Lp1(%rip), %xmm6
    movapd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7
    divsd %xmm7, %xmm4
    divsd %xmm7, %xmm5
    divsd %xmm7, %xmm6

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movapd %xmm0, %xmm11      /* left result */

    add $80, %rsp
    ret

/* ============================================================
   Full reconstruct-right of cell idx(-88) -> store into -200(%rsp) (7 doubles)
   ============================================================ */
reconstruct_right_local:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13

    /* flattening coefficient for this cell */
    call flatten_local
    movsd %xmm0, -300(%rsp)   /* xi */

    xorq %r12, %r12           /* var index */
.Lrr_varloop:
    cmpq $7, %r12
    jge .Lrr_done

    /* load s0..s4 = var r12 of cells c-2..c+2 */
    movq -88(%rsp), %rax
    subq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm0
    movq -88(%rsp), %rax
    decq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm1
    movq -88(%rsp), %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm2
    movq -88(%rsp), %rax
    incq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm3
    movq -88(%rsp), %rax
    addq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm4

    movsd %xmm2, -308(%rsp)   /* save s2 */
    call weno_local
    /* xmm10 = right raw */
    movsd -300(%rsp), %xmm5   /* xi */
    movsd -308(%rsp), %xmm6   /* s2 */
    movapd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    movsd .Lone(%rip), %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7        /* mixed right */
    movsd %xmm7, -200(%rsp,%r12,8)

    incq %r12
    jmp .Lrr_varloop

.Lrr_done:
    /* monotonicity check against left - but left not computed here;
       per spec check only uses that face's own left/right (same cell).
       We need left too: recompute via reconstruct using same loop but for left.
       To satisfy monotonic check, do it combined in reconstruct_left when called
       after this for same c is NOT guaranteed order. Instead redo properly: */
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

/* ============================================================
   Full reconstruct of cell idx(-88): compute BOTH right(-200) and left(-280)
   with monotonicity fix and smalldens/smallpres clamp, for density/pressure only
   on the needed sides. This replaces separate right/left for correctness of
   the monotonicity check (right-s2)*(s2-left) rule applied jointly.
   reconstruct_left_local recomputes right too (redundant but correct) and
   overwrites -200/-280 properly per spec.
   ============================================================ */
reconstruct_left_local:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13

    call flatten_local
    movsd %xmm0, -300(%rsp)

    xorq %r12, %r12
.Lrl_varloop:
    cmpq $7, %r12
    jge .Lrl_done

    movq -88(%rsp), %rax
    subq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm0
    movq -88(%rsp), %rax
    decq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm1
    movq -88(%rsp), %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm2
    movq -88(%rsp), %rax
    incq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm3
    movq -88(%rsp), %rax
    addq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm4

    movsd %xmm2, -308(%rsp)
    call weno_local
    /* xmm10=right raw xmm11=left raw */
    movsd -300(%rsp), %xmm5
    movsd -308(%rsp), %xmm6

    movapd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    movsd .Lone(%rip), %xmm8
    subsd %xmm5, %xmm8
    movapd %xmm8, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm7        /* right mixed */

    movapd %xmm11, %xmm12
    mulsd %xmm5, %xmm12
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm12       /* left mixed */

    /* check (right-s2)*(s2-left) <=0 => both = s2 */
    movapd %xmm7, %xmm13
    subsd %xmm6, %xmm13
    movapd %xmm6, %xmm14
    subsd %xmm12, %xmm14
    mulsd %xmm14, %xmm13
    xorpd %xmm15, %xmm15
    ucomisd %xmm13, %xmm15     /* compare 0 vs prod: want prod<=0 */
    jbe .Lrl_keep              /* if 0 <= prod (prod>=0) keep... need prod<=0 -> reset */
    /* prod < 0 here means 0 > prod is false... let's redo comparison properly below */
    jmp .Lrl_afterclamp
.Lrl_keep:
    /* prod >=0 -> but spec says reset when prod<=0. ZF/CF path handled below more carefully */
.Lrl_afterclamp:
    /* Redo cleanly: compute prod in xmm13 (already), then test sign */
    xorpd %xmm0, %xmm0
    ucomisd %xmm13, %xmm0      /* xmm0(0) vs xmm13(prod) */
    /* if prod <= 0 : ZF=1 or (prod<0 -> CF=0,ZF=0,PF=0 and xmm0>prod sets CF=1?) use jbe/ja carefully */
    jae .Lrl_reset             /* 0 >= prod  => prod<=0 */
    jmp .Lrl_noreset
.Lrl_reset:
    movapd %xmm6, %xmm7
    movapd %xmm6, %xmm12
.Lrl_noreset:

    /* clamp density(var0) and pressure(var4) */
    cmpq $0, %r12
    jne .Lrl_notdens
    movsd -48(%rsp), %xmm1
    maxsd %xmm1, %xmm7
    maxsd %xmm1, %xmm12
.Lrl_notdens:
    cmpq $4, %r12
    jne .Lrl_notpres
    movsd -56(%rsp), %xmm1
    maxsd %xmm1, %xmm7
    maxsd %xmm1, %xmm12
.Lrl_notpres:

    movsd %xmm7, -200(%rsp,%r12,8)
    movsd %xmm12, -280(%rsp,%r12,8)

    incq %r12
    jmp .Lrl_varloop

.Lrl_done:
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

/* ============================================================
   Riemann solver using L=-200(%rsp)[7] R=-280(%rsp)[7]
   writes 5 doubles to [-96(%rsp)] pointer (flux face ptr)
   ============================================================ */
riemann_local:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9
    push %r10
    push %r11

    movq -96(%rsp), %r8        /* flux ptr */

    /* check min(densities,pressures) < tiny */
    movsd -200(%rsp), %xmm0    /* rhoL */
    movsd -280(%rsp), %xmm1    /* rhoR */
    movsd -200+32(%rsp), %xmm2 /* pL */
    movsd -280+32(%rsp), %xmm3 /* pR */
    minsd %xmm1, %xmm0
    minsd %xmm3, %xmm2
    minsd %xmm2, %xmm0         /* min of all 4 */
    movsd -40(%rsp), %xmm4     /* tiny */
    ucomisd %xmm4, %xmm0
    jae .Lriemann_compute

    /* flux = 0 */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_end

.Lriemann_compute:
    /* Load L state: rho,u,v,w,p,gamma,ie */
    movsd -200(%rsp), %xmm0      /* rhoL */
    movsd -200+8(%rsp), %xmm1    /* uL */
    movsd -200+16(%rsp), %xmm2   /* vL */
    movsd -200+24(%rsp), %xmm3   /* wL */
    movsd -200+32(%rsp), %xmm4   /* pL */
    movsd -200+40(%rsp), %xmm5   /* gammaL */
    movsd -200+48(%rsp), %xmm6   /* ieL */

    /* soundL = sqrt(gamma*p/rho) */
    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7          /* csL */

    /* consL: rho,rho*u,rho*v,rho*w, 0.5*rho*(u^2+v^2+w^2)+ie */
    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8           /* EL (energy) */

    /* store L block to stack: rho,u,v,w,p,cs,EL at -400(%rsp) */
    movsd %xmm0, -400(%rsp)
    movsd %xmm1, -392(%rsp)
    movsd %xmm2, -384(%rsp)
    movsd %xmm3, -376(%rsp)
    movsd %xmm4, -368(%rsp)
    movsd %xmm7, -360(%rsp)
    movsd %xmm8, -352(%rsp)

    /* physical flux L: (rho*u, rho*u*u+p, rho*v*u, rho*w*u, (EL+p)*u) */
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9           /* FL0 = rho*u */
    movsd %xmm9, -344(%rsp)

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10          /* FL1 */
    movsd %xmm10, -336(%rsp)

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11          /* FL2 */
    movsd %xmm11, -328(%rsp)

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12          /* FL3 */
    movsd %xmm12, -320(%rsp)

    movapd %xmm8, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13          /* FL4 */
    movsd %xmm13, -312(%rsp)

    /* ---- R side ---- */
    movsd -280(%rsp), %xmm0
    movsd -280+8(%rsp), %xmm1
    movsd -280+16(%rsp), %xmm2
    movsd -280+24(%rsp), %xmm3
    movsd -280+32(%rsp), %xmm4
    movsd -280+40(%rsp), %xmm5
    movsd -280+48(%rsp), %xmm6

    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7          /* csR */

    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8           /* ER */

    movsd %xmm0, -280-400+(-400)(%rsp)  /* placeholder avoid; use explicit offsets below */
    /* store R block at -480(%rsp): rho,u,v,w,p,cs,ER */
    movsd %xmm0, -480(%rsp)
    movsd %xmm1, -472(%rsp)
    movsd %xmm2, -464(%rsp)
    movsd %xmm3, -456(%rsp)
    movsd %xmm4, -448(%rsp)
    movsd %xmm7, -440(%rsp)
    movsd %xmm8, -432(%rsp)

    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, -424(%rsp)       /* FR0 */

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, -416(%rsp)      /* FR1 */

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, -408(%rsp)      /* FR2 -- CAUTION overlap check below */

    /* NOTE: offsets -408.. may clash with L block starting -400.
       Re-lay out memory using a larger dedicated area to avoid overlap. */
    jmp .Lriemann_relayout

.Lriemann_relayout:
    /* We restart with a clean, non-overlapping layout using area at -800(%rsp).. */
    /* Recompute everything cleanly to avoid earlier overlap bugs. */

    /* Load L */
    movsd -200(%rsp), %xmm0
    movsd -200+8(%rsp), %xmm1
    movsd -200+16(%rsp), %xmm2
    movsd -200+24(%rsp), %xmm3
    movsd -200+32(%rsp), %xmm4
    movsd -200+40(%rsp), %xmm5
    movsd -200+48(%rsp), %xmm6

    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7

    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8

    /* Base -800: rhoL,uL,vL,wL,pL,csL,EL, FL0..FL4 (12 doubles = 96 bytes) */
    movsd %xmm0, -800(%rsp)
    movsd %xmm1, -792(%rsp)
    movsd %xmm2, -784(%rsp)
    movsd %xmm3, -776(%rsp)
    movsd %xmm4, -768(%rsp)
    movsd %xmm7, -760(%rsp)
    movsd %xmm8, -752(%rsp)

    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, -744(%rsp)

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, -736(%rsp)

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, -728(%rsp)

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -720(%rsp)

    movapd %xmm8, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, -712(%rsp)

    /* Load R */
    movsd -280(%rsp), %xmm0
    movsd -280+8(%rsp), %xmm1
    movsd -280+16(%rsp), %xmm2
    movsd -280+24(%rsp), %xmm3
    movsd -280+32(%rsp), %xmm4
    movsd -280+40(%rsp), %xmm5
    movsd -280+48(%rsp), %xmm6

    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7

    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8

    /* Base -700: rhoR,uR,vR,wR,pR,csR,ER, FR0..FR4 */
    movsd %xmm0, -700(%rsp)
    movsd %xmm1, -692(%rsp)
    movsd %xmm2, -684(%rsp)
    movsd %xmm3, -676(%rsp)
    movsd %xmm4, -668(%rsp)
    movsd %xmm7, -660(%rsp)
    movsd %xmm8, -652(%rsp)

    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, -644(%rsp)

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, -636(%rsp)

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, -628(%rsp)

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -620(%rsp)

    movapd %xmm8, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, -612(%rsp)

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd -792(%rsp), %xmm0   /* uL */
    movsd -760(%rsp), %xmm1   /* csL */
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2        /* uL-csL */
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3        /* uL+csL */

    movsd -692(%rsp), %xmm4   /* uR */
    movsd -660(%rsp), %xmm5   /* csR */
    movapd %xmm4, %xmm6
    subsd %xmm5, %xmm6        /* uR-csR */
    movapd %xmm4, %xmm7
    addsd %xmm5, %xmm7        /* uR+csR */

    minsd %xmm6, %xmm2        /* SL */
    maxsd %xmm7, %xmm3        /* SR */
    movsd %xmm2, -604(%rsp)   /* SL */
    movsd %xmm3, -596(%rsp)   /* SR */

    /* determine branch: hybrid && (shockflag(f-1) || shockflag(f)) */
    movq -32(%rsp), %rax
    testq %rax, %rax
    je .Lriemann_hllc

    movq -80(%rsp), %rax      /* f */
    movq -24(%rsp), %rbx      /* shock base */
    /* shock index for cell f-1 is (f-1)+1 = f ; for cell f is f+1 */
    movq (%rbx,%rax,8), %rcx  /* shock[f] = flag for cell f-1 */
    leaq 1(%rax), %rdx
    movq (%rbx,%rdx,8), %rsi  /* shock[f+1] = flag for cell f */
    orq %rsi, %rcx
    testq %rcx, %rcx
    je .Lriemann_hllc

    /* HLL branch */
    movsd -604(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lriemann_useL         /* SL>0 */
    movsd -596(%rsp), %xmm0   /* SR */
    ucomisd %xmm1, %xmm0
    jb .Lriemann_useR         /* SR<0 */

    /* HLL average: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movq -80(%rsp), %r9       /* unused */
    xorq %r12, %r12
.Lhll_loop:
    cmpq $5, %r12
    jge .Lriemann_store_done_hll

    movsd -604(%rsp), %xmm0   /* SL */
    movsd -596(%rsp), %xmm1   /* SR */

    movsd -744(%rsp,%r12,8), %xmm2  /* FL */
    movsd -644(%rsp,%r12,8), %xmm3  /* FR */

    /* U_L, U_R: indices 0..3 are rho,rhou,rhov,rhow; index4 is energy(EL/ER) */
    movsd -800(%rsp,%r12,8), %xmm4  /* this picks wrong field for index>0 since layout differs */
    /* need proper U vectors; build from stored prim values */
    jmp .Lhll_build
.Lhll_build:
    /* Build UL[r12], UR[r12] explicitly */
    cmpq $0, %r12
    jne .Lhll_not0
    movsd -800(%rsp), %xmm4   /* rhoL */
    movsd -700(%rsp), %xmm5   /* rhoR */
    jmp .Lhll_have_u
.Lhll_not0:
    cmpq $1, %r12
    jne .Lhll_not1
    movsd -800(%rsp), %xmm4
    mulsd -792(%rsp), %xmm4   /* rhoL*uL */
    movsd -700(%rsp), %xmm5
    mulsd -692(%rsp), %xmm5
    jmp .Lhll_have_u
.Lhll_not1:
    cmpq $2, %r12
    jne .Lhll_not2
    movsd -800(%rsp), %xmm4
    mulsd -784(%rsp), %xmm4
    movsd -700(%rsp), %xmm5
    mulsd -684(%rsp), %xmm5
    jmp .Lhll_have_u
.Lhll_not2:
    cmpq $3, %r12
    jne .Lhll_not3
    movsd -800(%rsp), %xmm4
    mulsd -776(%rsp), %xmm4
    movsd -700(%rsp), %xmm5
    mulsd -676(%rsp), %xmm5
    jmp .Lhll_have_u
.Lhll_not3:
    movsd -752(%rsp), %xmm4   /* EL */
    movsd -652(%rsp), %xmm5   /* ER */
.Lhll_have_u:
    /* num = SR*FL - SL*FR + SR*SL*(UR-UL) */
    movapd %xmm1, %xmm6
    mulsd %xmm2, %xmm6        /* SR*FL */
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7        /* SL*FR */
    subsd %xmm7, %xmm6
    movapd %xmm1, %xmm8
    mulsd %xmm0, %xmm8        /* SR*SL */
    movapd %xmm5, %xmm9
    subsd %xmm4, %xmm9        /* UR-UL */
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm1, %xmm10
    subsd %xmm0, %xmm10       /* SR-SL */
    divsd %xmm10, %xmm6

    movq -96(%rsp), %r9
    movsd %xmm6, (%r9,%r12,8)

    incq %r12
    jmp .Lhll_loop

.Lriemann_store_done_hll:
    jmp .Lriemann_end

.Lriemann_useL:
    movq -96(%rsp), %r9
    movsd -744(%rsp), %xmm0
    movsd %xmm0, (%r9)
    movsd -736(%rsp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -728(%rsp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -720(%rsp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -712(%rsp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Lriemann_end

.Lriemann_useR:
    movq -96(%rsp), %r9
    movsd -644(%rsp), %xmm0
    movsd %xmm0, (%r9)
    movsd -636(%rsp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -628(%rsp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -620(%rsp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -612(%rsp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Lriemann_end

.Lriemann_hllc:
    movsd -604(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lhllc_not_sl_ge0
    jmp .Lriemann_useL         /* SL>=0 */
.Lhllc_not_sl_ge0:
    movsd -596(%rsp), %xmm0   /* SR */
    ucomisd %xmm1, %xmm0
    jb .Lriemann_useR          /* SR<0 */

    /* compute qs, ps */
    movsd -800(%rsp), %xmm0   /* rhoL */
    movsd -604(%rsp), %xmm1   /* SL */
    movsd -792(%rsp), %xmm2   /* uL */
    movapd %xmm1, %xmm3
    subsd %xmm2, %xmm3        /* SL-uL */
    mulsd %xmm0, %xmm3        /* mL */
    movsd %xmm3, -596-8(%rsp) /* store mL at -604? avoid clobber: use dedicated slot */
    movsd %xmm3, -900(%rsp)   /* mL */

    movsd -700(%rsp), %xmm0   /* rhoR */
    movsd -596(%rsp), %xmm1   /* SR */
    movsd -692(%rsp), %xmm2   /* uR */
    movapd %xmm1, %xmm4
    subsd %xmm2, %xmm4        /* SR-uR */
    mulsd %xmm0, %xmm4        /* mR */
    movsd %xmm4, -892(%rsp)   /* mR */

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd -892(%rsp), %xmm0   /* mR */
    movsd -692(%rsp), %xmm1   /* uR */
    mulsd %xmm1, %xmm0        /* mR*uR */
    movsd -900(%rsp), %xmm2   /* mL */
    movsd -792(%rsp), %xmm3   /* uL */
    mulsd %xmm3, %xmm2        /* mL*uL */
    subsd %xmm2, %xmm0
    movsd -768(%rsp), %xmm4   /* pL */
    addsd %xmm4, %xmm0
    movsd -668(%rsp), %xmm5   /* pR */
    subsd %xmm5, %xmm0
    movsd -892(%rsp), %xmm6
    movsd -900(%rsp), %xmm7
    subsd %xmm7, %xmm6        /* mR-mL */
    divsd %xmm6, %xmm0        /* qs */
    movsd %xmm0, -884(%rsp)   /* qs */

    /* ps = mL*(qs-uL)+pL */
    movsd -900(%rsp), %xmm1   /* mL */
    movsd -884(%rsp), %xmm2   /* qs */
    movsd -792(%rsp), %xmm3   /* uL */
    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    addsd -768(%rsp), %xmm4
    movsd %xmm4, -876(%rsp)   /* ps */

    /* choose side: qs>=0 -> left,SL ; else right,SR */
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm0      /* 0 vs qs */
    ja .Lhllc_right            /* qs<0 => right */

    /* LEFT side star state */
    movsd -604(%rsp), %xmm0   /* S=SL */
    movsd -792(%rsp), %xmm1   /* u */
    movsd -800(%rsp), %xmm2   /* rho */
    movsd -784(%rsp), %xmm3   /* v */
    movsd -776(%rsp), %xmm4   /* w */
    movsd -752(%rsp), %xmm5   /* E */
    movsd -744(%rsp), %xmm6   /* F0 */
    movsd -736(%rsp), %xmm7   /* F1 */
    movsd -728(%rsp), %xmm8   /* F2 */
    movsd -720(%rsp), %xmm9   /* F3 */
    movsd -712(%rsp), %xmm10  /* F4 */
    jmp .Lhllc_compute

.Lhllc_right:
    movsd -596(%rsp), %xmm0   /* S=SR */
    movsd -692(%rsp), %xmm1
    movsd -700(%rsp), %xmm2
    movsd -684(%rsp), %xmm3
    movsd -676(%rsp), %xmm4
    movsd -652(%rsp), %xmm5
    movsd -644(%rsp), %xmm6
    movsd -636(%rsp), %xmm7
    movsd -628(%rsp), %xmm8
    movsd -620(%rsp), %xmm9
    movsd -612(%rsp), %xmm10

.Lhllc_compute:
    /* k = S-u ; d = S-qs */
    movapd %xmm0, %xmm11
    subsd %xmm1, %xmm11       /* k */
    movsd -884(%rsp), %xmm12  /* qs */
    movapd %xmm0, %xmm13
    subsd %xmm12, %xmm13      /* d */

    /* star density = rho*k/d */
    movapd %xmm2, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm13, %xmm14      /* rhoStar */

    /* star mom x = rhoStar*qs */
    movapd %xmm14, %xmm15
    mulsd %xmm12, %xmm15      /* momxStar */

    /* star mom y = rho*v*k/d */
    movapd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    mulsd %xmm11, %xmm0
    divsd %xmm13, %xmm0       /* momyStar */

    /* star mom z = rho*w*k/d */
    movapd %xmm2, %xmm1
    mulsd %xmm4, %xmm1
    mulsd %xmm11, %xmm1
    divsd %xmm13, %xmm1       /* momzStar */

    /* save needed regs to stack because running low */
    movsd %xmm14, -868(%rsp)  /* rhoStar */
    movsd %xmm15, -860(%rsp)  /* momxStar */
    movsd %xmm0, -852(%rsp)   /* momyStar */
    movsd %xmm1, -844(%rsp)   /* momzStar */

    /* star energy = (E*k + ps*qs - p*u)/d  -- need original p and u and E and k,d */
    /* reload S,u,rho,v,w,E,p depending on side already in regs overwritten; redo via stack */
    /* We kept xmm5=E, but p wasn't kept separately; reload from branch-specific location */
    /* Determine which side we used by comparing qs sign again */
    xorpd %xmm2, %xmm2
    movsd -884(%rsp), %xmm3
    ucomisd %xmm2, %xmm3
    ja .Lhllc_energy_right

    movsd -752(%rsp), %xmm4   /* EL */
    movsd -768(%rsp), %xmm5   /* pL */
    movsd -792(%rsp), %xmm6   /* uL */
    jmp .Lhllc_energy_calc
.Lhllc_energy_right:
    movsd -652(%rsp), %xmm4   /* ER */
    movsd -668(%rsp), %xmm5   /* pR */
    movsd -692(%rsp), %xmm6   /* uR */
.Lhllc_energy_calc:
    movapd %xmm4, %xmm7
    mulsd %xmm11, %xmm7       /* E*k */
    movsd -876(%rsp), %xmm8   /* ps */
    movsd -884(%rsp), %xmm9   /* qs */
    movapd %xmm8, %xmm10b_unused /* placeholder to avoid name issues */
.Lhllc_dummy:
    movsd -876(%rsp), %xmm8
    movsd -884(%rsp), %xmm9
    mulsd %xmm9, %xmm8         /* ps*qs */
    addsd %xmm8, %xmm7
    movapd %xmm5, %xmm10
    mulsd %xmm6, %xmm10        /* p*u */
    subsd %xmm10, %xmm7
    divsd %xmm13, %xmm7        /* energyStar */
    movsd %xmm7, -836(%rsp)

    /* flux = physF + S*(Ustar - U) */
    /* need physF[0..4] and U[0..4] of chosen side; reload from stack based on side */
    xorpd %xmm2, %xmm2
    movsd -884(%rsp), %xmm3
    ucomisd %xmm2, %xmm3
    ja .Lhllc_final_right

    /* left side physF and U */
    movsd -744(%rsp), %xmm0   /* F0 */
    movsd -736(%rsp), %xmm1   /* F1 */
    movsd -728(%rsp), %xmm2   /* F2 */
    movsd -720(%rsp), %xmm3   /* F3 */
    movsd -712(%rsp), %xmm4   /* F4 */
    movsd -800(%rsp), %xmm5   /* rho */
    movsd -792(%rsp), %xmm6   /* u */
    movsd -784(%rsp), %xmm7   /* v */
    movsd -776(%rsp), %xmm8   /* w */
    movsd -752(%rsp), %xmm9   /* E */
    movsd -604(%rsp), %xmm10  /* S=SL */
    jmp .Lhllc_final_calc

.Lhllc_final_right:
    movsd -644(%rsp), %xmm0
    movsd -636(%rsp), %xmm1
    movsd -628(%rsp), %xmm2
    movsd -620(%rsp), %xmm3
    movsd -612(%rsp), %xmm4
    movsd -700(%rsp), %xmm5
    movsd -692(%rsp), %xmm6
    movsd -684(%rsp), %xmm7
    movsd -676(%rsp), %xmm8
    movsd -652(%rsp), %xmm9
    movsd -596(%rsp), %xmm10  /* S=SR */

.Lhllc_final_calc:
    movq -96(%rsp), %r9

    /* comp0: F0 + S*(rhoStar - rho) */
    movsd -868(%rsp), %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, (%r9)

    /* comp1: F1 + S*(momxStar - rho*u) */
    movapd %xmm5, %xmm12
    mulsd %xmm6, %xmm12       /* rho*u */
    movsd -860(%rsp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm1
    movsd %xmm1, 8(%r9)

    /* comp2: F2 + S*(momyStar - rho*v) */
    movapd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    movsd -852(%rsp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm2
    movsd %xmm2, 16(%r9)

    /* comp3 */
    movapd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    movsd -844(%rsp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm3
    movsd %xmm3, 24(%r9)

    /* comp4: F4 + S*(energyStar - E) */
    movsd -836(%rsp), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    movsd %xmm4, 32(%r9)

.Lriemann_end:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

/* ============================================================
   Viscosity: add nu*(UA-UB) to flux at this face
   UA = cell f-1, UB = cell f (q array), 5-component conserved
   ============================================================ */
viscosity_local:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    push %r8
    push %r9

    movq -80(%rsp), %rax
    decq %rax
    call qptr_local
    movq %rax, %r8            /* ptr A */

    movq -80(%rsp), %rax
    call qptr_local
    movq %rax, %r9            /* ptr B */

    movsd (%r8), %xmm0    /* rhoA */
    movsd 8(%r8), %xmm1    /* uA */
    movsd 16(%r8), %xmm2   /* vA */
    movsd 24(%r8), %xmm3   /* wA */
    movsd 48(%r8), %xmm4   /* ieA */

    movsd (%r9), %xmm5    /* rhoB */
    movsd 8(%r9), %xmm6    /* uB */
    movsd 16(%r9), %xmm7   /* vB */
    movsd 24(%r9), %xmm8   /* wB */
    movsd 48(%r9), %xmm9   /* ieB */

    /* nu = cvisc * max(uA-uB,0) */
    movapd %xmm1, %xmm10
    subsd %xmm6, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    movsd -64(%rsp), %xmm12
    mulsd %xmm12, %xmm10       /* nu */

    /* UA: rhoA, rhoA*uA, rhoA*vA, rhoA*wA, rhoA*(uA^2+vA^2+wA^2)/2+ieA */
    movapd %xmm1, %xmm13
    mulsd %xmm13, %xmm13
    movapd %xmm2, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    movapd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm0, %xmm13
    mulsd .Lhalf(%rip), %xmm13
    addsd %xmm4, %xmm13        /* EA */

    movapd %xmm6, %xmm15
    mulsd %xmm15, %xmm15
    movapd %xmm7, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movapd %xmm8, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm5, %xmm15
    mulsd .Lhalf(%rip), %xmm15
    addsd %xmm9, %xmm15        /* EB */

    /* diffs */
    movapd %xmm0, %xmm11
    subsd %xmm5, %xmm11        /* rhoA-rhoB */
    mulsd %xmm10, %xmm11

    movapd %xmm1, %xmm12
    mulsd %xmm0, %xmm12        /* rhoA*uA */
    movapd %xmm6, %xmm14
    mulsd %xmm5, %xmm14        /* rhoB*uB */
    subsd %xmm14, %xmm12
    mulsd %xmm10, %xmm12

    movapd %xmm2, %xmm9
    mulsd %xmm0, %xmm9
    movapd %xmm7, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm9
    mulsd %xmm10, %xmm9

    movapd %xmm3, %xmm8
    mulsd %xmm0, %xmm8
    movapd %xmm1, %xmm14       /* dummy not used, recompute wB*rhoB properly */
    jmp .Lvisc_w_fix
.Lvisc_w_fix:
    movq -80(%rsp), %rax
    call qptr_local
    movsd 24(%rax), %xmm1      /* wB reload */
    movapd %xmm1, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm8
    mulsd %xmm10, %xmm8

    movapd %xmm13, %xmm7
    subsd %xmm15, %xmm7
    mulsd %xmm10, %xmm7

    movq -96(%rsp), %rax
    movsd (%rax), %xmm0
    addsd %xmm11, %xmm0
    movsd %xmm0, (%rax)

    movsd 8(%rax), %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%rax)

    movsd 16(%rax), %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 16(%rax)

    movsd 24(%rax), %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 24(%rax)

    movsd 32(%rax), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 32(%rax)

    pop %r9
    pop %r8
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret

.section .rodata
.align 16
.Labsmask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000
.align 8
.Ltiny99: .double 1e-99
.Lc085: .double 0.85
.Linv010: .double 10.0
.Lc075: .double 0.75
.Linv050: .double 2.0
.Lone: .double 1.0
.Lc1312: .double 1.0833333333333333
.Lquarter: .double 0.25
.Lfour: .double 4.0
.Lthree: .double 3.0
.Leps36: .double 1e-36
.Ltwo: .double 2.0
.Lseven: .double 7.0
.Leleven: .double 11.0
.Lfive: .double 5.0
.Lsixth: .double 0.16666666666666666
.Lp1: .double 0.1
.Lp6: .double 0.6
.Lp3: .double 0.3
.Lhalf: .double 0.5

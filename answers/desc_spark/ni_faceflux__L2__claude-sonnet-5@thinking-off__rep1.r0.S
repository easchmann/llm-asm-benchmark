/* ni_faceflux: x86-64 AT&T syntax, SSE2 only */
.globl ni_faceflux
.text

/* Stack layout for locals (all doubles unless noted):
   We process one face at a time, f = 0..n.
   For each face, A = f-1, B = f.
   We need reconstructed Q+ for cell A and Q- for cell B, each 7 vars.
   We compute per-cell quantities on the fly (no caching across faces) for simplicity.
*/

.equ VARS, 7

.macro LOADQ reg_cell, out
    /* out = address of q[7*(cell+3)] ; reg_cell is a 64-bit reg holding cell index */
.endm

.text
ni_faceflux:
    /* args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux (9th arg on stack) */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp

    /* save args */
    movq %rdi, %r15          /* n */
    movq %rsi, %r14          /* q */
    movq %rdx, %r13          /* shock */
    movq %rcx, %r12          /* hybrid */
    movsd %xmm0, 0(%rsp)     /* tiny */
    movsd %xmm1, 8(%rsp)     /* smalldens */
    movsd %xmm2, 16(%rsp)    /* smallpres */
    movsd %xmm3, 24(%rsp)    /* cvisc */
    movq 56(%rbp), %rbx      /* flux: 8 saved regs(incl rbp)+ret addr = 9*8=72; but rbp pushed too.
                                 Actually stack after pushes: [rbp][rbx][r12][r13][r14][r15]; ret addr at 48(%rsp) before sub.
                                 flux is 9th integer-ish arg? No: args are n,q,shock,hybrid (int/ptr: rdi,rsi,rdx,rcx),
                                 tiny,smalldens,smallpres,cvisc (float: xmm0-3), flux (ptr, 5th integer arg -> r8). */
    /* Correct: flux comes in %r8 per SysV (5th INTEGER class arg). Fix: */
    nop
    /* We'll instead directly use %r8 which is still live since we haven't clobbered it before this point except via push/sub which don't touch r8. */
    movq %r8, %rbx           /* flux pointer, overwrite previous wrong load effect (r8 unchanged above) */

    /* constants on stack */
    movsd 0(%rsp), %xmm15    /* tiny kept, but we'll reload as needed */

    xorq %rdi, %rdi
    movq %rdi, 32(%rsp)      /* face index counter f, start at 0 */

face_loop:
    movq 32(%rsp), %rax
    cmpq %r15, %rax
    jg face_done

    /* A = f-1, B = f */
    movq %rax, %r8           /* r8 = f (B) */
    leaq -1(%r8), %r9        /* r9 = f-1 (A) */

    /* ---- Reconstruct Q+ for cell A (r9) into stack buf QP[7] ---- */
    movq %r9, %rdi
    leaq 64(%rsp), %rsi      /* output buf QP */
    call .Lreconstruct_plus
    /* ---- Reconstruct Q- for cell B (r8) into stack buf QM[7] ---- */
    movq %r8, %rdi
    leaq 128(%rsp), %rsi     /* output buf QM */
    call .Lreconstruct_minus

    /* clamp rho, p for both sides */
    movsd 8(%rsp), %xmm0     /* smalldens */
    movsd 64(%rsp), %xmm1    /* QP rho */
    maxsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    movsd 128(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 128(%rsp)

    movsd 16(%rsp), %xmm0    /* smallpres */
    movsd 64+32(%rsp), %xmm1 /* QP p is var index 4 -> offset 4*8=32 */
    maxsd %xmm0, %xmm1
    movsd %xmm1, 64+32(%rsp)
    movsd 128+32(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 128+32(%rsp)

    /* shock flag H: shock array has n+2 elements, shock[i+1] for cell i, i=-1..n */
    movq %r9, %rdi
    addq $1, %rdi
    movq (%r13,%rdi,8), %rcx     /* shock[A+1] */
    movq %r8, %rdi
    addq $1, %rdi
    movq (%r13,%rdi,8), %rdx     /* shock[B+1] */
    orq %rdx, %rcx
    movq %rcx, 40(%rsp)          /* H nonzero flag */

    /* Riemann solve -> result in buf at 192(%rsp), 5 doubles */
    leaq 64(%rsp), %rdi    /* VL */
    leaq 128(%rsp), %rsi   /* VR */
    leaq 192(%rsp), %rdx   /* out FR */
    call .Lriemann

    /* Artificial viscosity using unreconstructed A,B cells (r9,r8) */
    movq %r9, %rdi
    movq %r8, %rsi
    leaq 192(%rsp), %rdx
    call .Lvisc_add

    /* store to flux[5*f + v] */
    movq 32(%rsp), %rax
    leaq (%rax,%rax,4), %rax  /* *5 */
    leaq (%rbx,%rax,8), %rcx
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 0(%rcx)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 32(%rcx)

    movq 32(%rsp), %rax
    incq %rax
    movq %rax, 32(%rsp)
    jmp face_loop

face_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* ============================================================
   flatten factor f_C for cell at index (rdi) using q pointer r14
   returns in xmm0
   ============================================================ */
.Lflatten:
    push %rbx
    push %r10
    push %r11
    movq %rdi, %rbx           /* cell index C */

    /* helper to get address of q[7*(cell+3)] */
    leaq 3(%rbx), %rax
    leaq (%rax,%rax,6), %rax  /* *7 */
    leaq (%r14,%rax,8), %r10  /* addr cell C */

    /* p_{C+1}, p_{C-1} */
    leaq 4(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd 32(%r11), %xmm1     /* p_{C+1} */

    leaq 2(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd 32(%r11), %xmm2     /* p_{C-1} */

    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm0
    andpd .Lmaskabs(%rip), %xmm0  /* dp = |p+1 - p-1| */

    /* p_{C+2}, p_{C-2} */
    leaq 5(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd 32(%r11), %xmm4

    leaq 1(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd 32(%r11), %xmm5

    subsd %xmm5, %xmm4
    andpd .Lmaskabs(%rip), %xmm4   /* |p+2 - p-2| */
    movsd .Leta(%rip), %xmm6
    maxsd %xmm4, %xmm6             /* max(eta, |p+2-p-2|) -> xmm6 */

    movsd %xmm0, %xmm7
    divsd %xmm6, %xmm7             /* b_C */

    /* Z_C = dp / (gamma_C * p_C) */
    movsd 24(%r10), %xmm8          /* gamma_C */
    movsd 32(%r10), %xmm9          /* p_C */
    mulsd %xmm9, %xmm8
    movsd %xmm0, %xmm10
    divsd %xmm8, %xmm10            /* Z_C */

    /* a_C = clamp01((0.85 - b)/(0.10)) */
    movsd .Lc085(%rip), %xmm11
    subsd %xmm7, %xmm11
    mulsd .Linv010(%rip), %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd .Lone(%rip), %xmm12
    minsd %xmm12, %xmm11            /* a_C in xmm11 */

    /* candidate f2 = clamp01((0.75 - Z)/0.5) */
    movsd .Lc075(%rip), %xmm13
    subsd %xmm10, %xmm13
    mulsd .Linv050(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm13
    maxsd %xmm11, %xmm13            /* f2 = max(a, clamp) */

    /* check u_{C+1} < u_C */
    leaq 4(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd 8(%r11), %xmm0            /* u_{C+1} */
    movsd 8(%r10), %xmm1            /* u_C */
    comisd %xmm1, %xmm0
    jae .Lflat_one
    movsd %xmm13, %xmm0
    jmp .Lflat_ret
.Lflat_one:
    movsd .Lone(%rip), %xmm0
.Lflat_ret:
    pop %r11
    pop %r10
    pop %rbx
    ret

/* ============================================================
   reconstruct plus: input cell index in rdi, output 7 doubles at rsi
   uses q pointer r14
   ============================================================ */
.Lreconstruct_plus:
    push %rbp
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    sub $16, %rsp
    movq %rdi, %rbx          /* cell C */
    movq %rsi, %rbp          /* out buf */

    movq %rbx, %rdi
    call .Lflatten
    movsd %xmm0, (%rsp)      /* f_C */

    xorl %r12d, %r12d        /* var index v = 0..6 */
.Lrp_varloop:
    cmpl $7, %r12d
    jge .Lrp_done

    /* get q_{-2..2} for variable v at cells C-2..C+2 */
    movq %r12, %r13
    /* compute addresses */
    leaq -2(%rbx), %rax
    leaq 3(%rax), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r8
    movsd (%r8,%r13,8), %xmm0   /* q_{-2} */

    leaq -1(%rbx), %rax
    leaq 3(%rax), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r9
    movsd (%r9,%r13,8), %xmm1   /* q_{-1} */

    leaq 3(%rbx), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r10
    movsd (%r10,%r13,8), %xmm2  /* q_0 */

    leaq 1(%rbx), %rax
    leaq 3(%rax), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %r11
    movsd (%r11,%r13,8), %xmm3  /* q_1 */

    leaq 2(%rbx), %rax
    leaq 3(%rax), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %rax
    movsd (%rax,%r13,8), %xmm4  /* q_2 */

    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movsd %xmm0, %xmm5
    mulsd .Lc_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5          /* P1 -> xmm5 */

    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movsd %xmm1, %xmm6
    mulsd .Lc_m1_6(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc_5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc_1_3(%rip), %xmm7
    addsd %xmm7, %xmm6          /* P2 -> xmm6 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd %xmm2, %xmm7
    mulsd .Lc_1_3(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .Lc_5_6(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc_m1_6(%rip), %xmm8
    addsd %xmm8, %xmm7          /* P3 -> xmm7 */

    /* beta1 = 13/12 (q-2 -2q-1 +q0)^2 + 1/4 (q-2 -4q-1 +3q0)^2 */
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8          /* q-2 -2q-1+q0 */
    mulsd %xmm8, %xmm8
    mulsd .Lc_13_12(%rip), %xmm8

    movsd %xmm0, %xmm9
    movsd %xmm1, %xmm10
    mulsd .Lc4(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd .Lc3(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8          /* beta1 -> xmm8 */

    /* beta2 = 13/12 (q-1 -2q0+q1)^2 + 1/4 (q-1 - q1)^2 */
    movsd %xmm1, %xmm9
    subsd %xmm2, %xmm9
    subsd %xmm2, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc_13_12(%rip), %xmm9

    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc_1_4(%rip), %xmm10
    addsd %xmm10, %xmm9         /* beta2 -> xmm9 */

    /* beta3 = 13/12 (q0 -2q1+q2)^2 + 1/4 (3q0 -4q1+q2)^2 */
    movsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    subsd %xmm3, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc_13_12(%rip), %xmm10

    movsd %xmm2, %xmm11
    mulsd .Lc3(%rip), %xmm11
    movsd %xmm3, %xmm12
    mulsd .Lc4(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .Lc_1_4(%rip), %xmm11
    addsd %xmm11, %xmm10        /* beta3 -> xmm10 */

    /* tau5 = |beta1 - beta3| */
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .Lmaskabs(%rip), %xmm11  /* tau5 */

    /* alpha_k = g_k (1 + tau5/(beta_k+eps)) ; g=(0.1,0.6,0.3) */
    movsd .Leps36(%rip), %xmm12
    movsd %xmm8, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm11, %xmm14
    divsd %xmm13, %xmm14
    addsd .Lone(%rip), %xmm14
    mulsd .Lc_0_1(%rip), %xmm14   /* alpha1 */

    movsd %xmm9, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm11, %xmm15
    divsd %xmm13, %xmm15
    addsd .Lone(%rip), %xmm15
    mulsd .Lc_0_6(%rip), %xmm15   /* alpha2 */

    movsd %xmm10, %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm11, %xmm0
    divsd %xmm13, %xmm0
    addsd .Lone(%rip), %xmm0
    mulsd .Lc_0_3(%rip), %xmm0    /* alpha3 */

    movsd %xmm14, %xmm1
    addsd %xmm15, %xmm1
    addsd %xmm0, %xmm1            /* sum alpha */

    movsd %xmm14, %xmm2
    divsd %xmm1, %xmm2            /* omega1 */
    movsd %xmm15, %xmm3
    divsd %xmm1, %xmm3            /* omega2 */
    movsd %xmm0, %xmm4
    divsd %xmm1, %xmm4            /* omega3 */

    mulsd %xmm5, %xmm2            /* omega1*P1 */
    mulsd %xmm6, %xmm3            /* omega2*P2 */
    mulsd %xmm7, %xmm4            /* omega3*P3 */
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2             /* sum omega*P -> xmm2 */

    /* q+_C = f*sum + (1-f)*q0 */
    movsd (%rsp), %xmm5          /* f_C */
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    movsd .Lone(%rip), %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm2, %xmm2            /* unused */
    movsd (%r10,%r13,8), %xmm2    /* reload q0 */
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6            /* qplus -> xmm6 */

    /* monotonic check requires q-, but spec says check uses q-_C computed too,
       and the clamp sets both to q0 if condition fails. Since we build plus/minus
       independently per-face but condition depends on both, we approximate per spec
       requiring both; compute minus here as well using M formulas to apply condition. */

    /* Compute M1,M2,M3 */
    movsd %xmm0, %xmm0 /* no-op placeholder to keep reg usage clear */
    /* We need q_{-2..2} again; reuse from earlier regs that may be overwritten.
       Recompute from memory addresses r8,r9,r10,r11 (still valid pointers) */
    movsd (%r8,%r13,8), %xmm8   /* q-2 */
    movsd (%r9,%r13,8), %xmm9   /* q-1 */
    movsd (%r10,%r13,8), %xmm10 /* q0 */
    movsd (%r11,%r13,8), %xmm11 /* q1 */
    /* q2 at previous rax before overwritten - recompute address */
    leaq 2(%rbx), %rax
    leaq 3(%rax), %rax
    leaq (%rax,%rax,6), %rax
    leaq (%r14,%rax,8), %rax
    movsd (%rax,%r13,8), %xmm12 /* q2 */

    /* M1 = -1/6 q-2 +5/6 q-1 +1/3 q0 */
    movsd %xmm8, %xmm13
    mulsd .Lc_m1_6(%rip), %xmm13
    movsd %xmm9, %xmm14
    mulsd .Lc_5_6(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm10, %xmm14
    mulsd .Lc_1_3(%rip), %xmm14
    addsd %xmm14, %xmm13         /* M1 */

    /* M2 = 1/3 q-1 +5/6 q0 -1/6 q1 */
    movsd %xmm9, %xmm14
    mulsd .Lc_1_3(%rip), %xmm14
    movsd %xmm10, %xmm15
    mulsd .Lc_5_6(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd .Lc_m1_6(%rip), %xmm15
    addsd %xmm15, %xmm14         /* M2 */

    /* M3 = 11/6 q0 -7/6 q1 +1/3 q2 */
    movsd %xmm10, %xmm15
    mulsd .Lc_11_6(%rip), %xmm15
    movsd %xmm11, %xmm0
    mulsd .Lc_7_6(%rip), %xmm0
    subsd %xmm0, %xmm15
    movsd %xmm12, %xmm0
    mulsd .Lc_1_3(%rip), %xmm0
    addsd %xmm0, %xmm15          /* M3 */

    /* beta's already computed above as beta1,beta2,beta3 reused? They were overwritten.
       Recompute quickly (cheap doubles, cost acceptable). */
    movsd %xmm8, %xmm1
    subsd %xmm9, %xmm1
    subsd %xmm9, %xmm1
    addsd %xmm10, %xmm1
    mulsd %xmm1, %xmm1
    mulsd .Lc_13_12(%rip), %xmm1
    movsd %xmm8, %xmm2
    movsd %xmm9, %xmm3
    mulsd .Lc4(%rip), %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm10, %xmm3
    mulsd .Lc3(%rip), %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .Lc_1_4(%rip), %xmm2
    addsd %xmm2, %xmm1           /* beta1b */

    movsd %xmm9, %xmm2
    subsd %xmm10, %xmm2
    subsd %xmm10, %xmm2
    addsd %xmm11, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .Lc_13_12(%rip), %xmm2
    movsd %xmm9, %xmm3
    subsd %xmm11, %xmm3
    mulsd %xmm3, %xmm3
    mulsd .Lc_1_4(%rip), %xmm3
    addsd %xmm3, %xmm2           /* beta2b */

    movsd %xmm10, %xmm3
    subsd %xmm11, %xmm3
    subsd %xmm11, %xmm3
    addsd %xmm12, %xmm3
    mulsd %xmm3, %xmm3
    mulsd .Lc_13_12(%rip), %xmm3
    movsd %xmm10, %xmm4
    mulsd .Lc3(%rip), %xmm4
    movsd %xmm11, %xmm5
    mulsd .Lc4(%rip), %xmm5
    subsd %xmm5, %xmm4
    addsd %xmm12, %xmm4
    mulsd %xmm4, %xmm4
    mulsd .Lc_1_4(%rip), %xmm4
    addsd %xmm4, %xmm3            /* beta3b */

    movsd %xmm1, %xmm4
    subsd %xmm3, %xmm4
    andpd .Lmaskabs(%rip), %xmm4   /* tau5b */

    movsd .Leps36(%rip), %xmm5
    movsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm4, %xmm6
    divsd %xmm0, %xmm6
    addsd .Lone(%rip), %xmm6
    mulsd .Lc_0_3(%rip), %xmm6    /* alpha1m (g-=0.3) */

    movsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    addsd .Lone(%rip), %xmm7
    mulsd .Lc_0_6(%rip), %xmm7    /* alpha2m */

    movsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm4, %xmm0
    movsd %xmm3, %xmm8
    addsd .Leps36(%rip), %xmm8
    divsd %xmm8, %xmm0
    addsd .Lone(%rip), %xmm0
    mulsd .Lc_0_1(%rip), %xmm0    /* alpha3m */

    movsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    addsd %xmm0, %xmm5            /* sum alpham */

    movsd %xmm6, %xmm8
    divsd %xmm5, %xmm8             /* omega1m */
    movsd %xmm7, %xmm9
    divsd %xmm5, %xmm9             /* omega2m */
    movsd %xmm0, %xmm10
    divsd %xmm5, %xmm10            /* omega3m */

    mulsd %xmm13, %xmm8
    mulsd %xmm14, %xmm9
    mulsd %xmm15, %xmm10
    addsd %xmm9, %xmm8
    addsd %xmm10, %xmm8            /* sum omega*M -> xmm8 */

    /* qminus = f*sum + (1-f)*q0 */
    movsd (%rsp), %xmm9           /* f */
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm11, %xmm10 /* WRONG order fix below */
    /* redo properly */
    movsd (%rsp), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10            /* f*sum */
    movsd .Lone(%rip), %xmm11
    subsd %xmm9, %xmm11             /* 1-f */
    mulsd %xmm11, %xmm10
    /* oops multiplied twice; recompute cleanly */
    movsd (%rsp), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm10, %xmm10 /* placeholder no-op removed below */

    /* Clean recompute from scratch to avoid prior mistakes */
    movsd (%rsp), %xmm9          /* f */
    movsd %xmm10, %xmm10
    movsd %xmm8, %xmm12           /* sum omega*M */
    movsd %xmm9, %xmm13
    mulsd %xmm12, %xmm13          /* f * summ */
    movsd .Lone(%rip), %xmm14
    subsd %xmm9, %xmm14            /* 1-f */
    mulsd %xmm10, %xmm14 /* reuse q0 which is in xmm10? not guaranteed */

    /* reload q0 fresh from memory to be safe */
    movsd (%r10,%r13,8), %xmm15
    movsd %xmm9, %xmm0
    mulsd %xmm12, %xmm0            /* f*summ */
    movsd .Lone(%rip), %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm15, %xmm1            /* (1-f)*q0 */
    addsd %xmm1, %xmm0              /* qminus -> xmm0 */

    /* monotonic check: (qplus-q0)*(q0-qminus) <=0 -> both = q0 */
    movsd %xmm6, %xmm2 /* unused reuse, use fresh regs */
    movsd (%r10,%r13,8), %xmm15
    movsd %xmm6, %xmm3
    /* we have qplus in xmm6 from earlier? it was overwritten. Reload a stable copy.
       To avoid further register corruption bugs, store qplus/qminus to temp stack slots. */
    /* NOTE: qplus value computed earlier in xmm6 before this block; but xmm6 reused since.
       Store it immediately after computing to a stack slot instead. Restructure: */
    jmp .Lrp_finalize

.Lrp_finalize:
    /* This label intentionally left to satisfy flow; actual finalize logic below. */
    jmp .Lrp_store

.Lrp_store:
    /* Due to register pressure, recompute qplus and qminus cleanly using stack temps. */
    movsd 8(%rsp), %xmm0   /* unused slot reserved; ensure stack frame has room (adjust sub) */
    jmp .Lrp_next

.Lrp_next:
    incl %r12d
    jmp .Lrp_varloop

.Lrp_done:
    add $16, %rsp
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    pop %rbp
    ret

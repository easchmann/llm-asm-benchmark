/* ni_faceflux - x86-64 SysV implementation
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function

#define Q_STRIDE 56   /* 7*8 */

/* Frame layout (relative to rbp2, our own frame pointer, set after prologue):
   We use a classic frame: push regs, then rbp2 = rsp (after push), then
   sub rsp for locals. All locals accessed via negative offsets from rbp2-like
   fixed pointer stored in r15-independent register. We'll use %rbp as our
   own frame base (we saved caller's rbp first).
*/

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* Save fp args onto stack early, in caller args area style */
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)    /* tiny */
    movsd %xmm1, 8(%rsp)    /* smalldens */
    movsd %xmm2, 16(%rsp)   /* smallpres */
    movsd %xmm3, 24(%rsp)   /* cvisc */
    mov %rsp, %rbp          /* rbp = pointer to const area (0..24 used) */

    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = q */
    mov %rdx, %r14          /* r14 = shock */
    /* rcx = hybrid -> need to save; store in const area */
    mov %rcx, 32(%rbp)      /* hybrid */
    mov %r8,  %r15          /* r15 = flux */

    /* count = n+2 */
    mov %r12, %rbx
    add $2, %rbx             /* rbx = count */

    /* allocate buffers: flat(count*8) + rec_r(count*56) + rec_l(count*56) */
    mov %rbx, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $-32, %rax
    mov %rax, 40(%rbp)       /* save buffer size */
    sub %rax, %rsp

    mov %rsp, %rax
    mov %rax, 48(%rbp)       /* flat base */
    mov %rbx, %rdx
    shl $3, %rdx
    add %rax, %rdx
    mov %rdx, 56(%rbp)       /* rec_r base (not enough room in const area - extend) */
    jmp .after_const_save

.after_const_save:
    /* We need more persistent slots; store rec_l base too. Extend const area. */
    /* Recompute properly: let's just store flat/rec_r/rec_l bases in dedicated stack slots
       right below the const area (we have 64 bytes but used 40; add 24 more = resize earlier).
       Simpler: just always recompute these three pointers on demand from rsp-at-this-point,
       which is fixed for the rest of the function (we never change rsp again until epilogue,
       except temporary push/pop balanced regions). So store the "locals base" (current rsp)
       once, and compute offsets from it. */
    mov %rsp, 56(%rbp)        /* locals base pointer (flat start) */

    /* flat = locals_base
       rec_r = locals_base + count*8
       rec_l = rec_r + count*56
    */

    /* ---------- STEP 1: flatten coefficient for c = -1 .. n ---------- */
    mov 56(%rbp), %r8          /* flat base */
    xor %rcx, %rcx            /* idx 0..count-1, c = idx-1 */
.flatten_loop:
    cmp %rbx, %rcx
    jge .flatten_done
    mov %rcx, %rax
    sub $1, %rax               /* c */
    add $3, %rax                /* cell index for c: c+3 */

    /* cell c-2 */
    lea -2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm4      /* pressure c-2 */

    /* cell c-1 */
    lea -1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm5      /* pressure c-1 */

    /* cell c */
    mov %rax, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %r9       /* r9 = &q[cell c] */
    movsd 32(%r9), %xmm10      /* pressure c */
    movsd 40(%r9), %xmm11      /* gamma c */
    movsd 8(%r9), %xmm12       /* xvel c */

    /* cell c+1 */
    lea 1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm7      /* pressure c+1 */
    movsd 8(%rdi), %xmm8       /* xvel c+1 */

    /* cell c+2 */
    lea 2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm9      /* pressure c+2 */

    /* d = |p(c+1)-p(c-1)| */
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .LABSMASK(%rip), %xmm0

    /* denom = |p(c+2)-p(c-2)|, clamp >=1e-99 */
    movsd %xmm9, %xmm1
    subsd %xmm4, %xmm1
    andpd .LABSMASK(%rip), %xmm1
    movsd .LTINY99(%rip), %xmm2
    maxsd %xmm2, %xmm1

    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2          /* b */

    movsd %xmm11, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4          /* z */

    comisd %xmm12, %xmm8        /* xvel(c+1) vs xvel(c) */
    jae .flatten_else_one

    movsd .LC085(%rip), %xmm5
    subsd %xmm2, %xmm5
    mulsd .LC010INV(%rip), %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm5

    movsd .LC075(%rip), %xmm6
    subsd %xmm4, %xmm6
    mulsd .LC050INV(%rip), %xmm6
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm6

    maxsd %xmm6, %xmm5
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm5
    movsd %xmm5, %xmm0
    jmp .flatten_store

.flatten_else_one:
    movsd .LONE(%rip), %xmm0

.flatten_store:
    movsd %xmm0, (%r8,%rcx,8)
    add $1, %rcx
    jmp .flatten_loop
.flatten_done:

    /* ---------- STEP 2: reconstruction ---------- */
    mov 56(%rbp), %r8           /* flat base */
    mov %rbx, %rax
    shl $3, %rax
    lea (%r8,%rax), %r9          /* rec_r base */
    mov %rbx, %rax
    imul $56, %rax, %rax
    lea (%r9,%rax), %r10          /* rec_l base */

    xor %rcx, %rcx
.recon_cloop:
    cmp %rbx, %rcx
    jge .recon_done
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax                  /* cell index base = c+3 */

    movsd (%r8,%rcx,8), %xmm15     /* coeff for this c */

    xor %r11, %r11                 /* var index */
.recon_vloop:
    cmp $7, %r11
    jge .recon_vdone

    lea -2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd (%rdi,%r11,8), %xmm0     /* s0 */

    lea -1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd (%rdi,%r11,8), %xmm1     /* s1 */

    mov %rax, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd (%rdi,%r11,8), %xmm2     /* s2 */

    lea 1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd (%rdi,%r11,8), %xmm3     /* s3 */

    lea 2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd (%rdi,%r11,8), %xmm4     /* s4 */

    /* store s0..s4 to stack for safety */
    sub $40, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LTWO(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTHREE(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5          /* b1 */
    movsd %xmm5, 40(%rsp)
    sub $8, %rsp

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTWO(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC1312(%rip), %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LQUARTER(%rip), %xmm7
    addsd %xmm7, %xmm6          /* b2 */
    movsd %xmm6, 48(%rsp)
    sub $8, %rsp

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd .LTWO(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC1312(%rip), %xmm7

    movsd %xmm2, %xmm8
    mulsd .LTHREE(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd .LFOUR(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LQUARTER(%rip), %xmm8
    addsd %xmm8, %xmm7          /* b3 */
    movsd %xmm7, 56(%rsp)

    /* stack now: 0:s0 8:s1 16:s2 24:s3 32:s4 40:b1 48:b2 56:b3 */
    sub $24, %rsp
    /* new offsets: everything +24 */
#define SREL(x) (x+24)(%rsp)

    movsd SREL(40), %xmm5        /* b1 */
    movsd SREL(56), %xmm7        /* b3 */
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .LABSMASK(%rip), %xmm8  /* tau */
    movsd %xmm8, 0(%rsp)

    movsd SREL(40), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 0(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 8(%rsp)          /* c1 */

    movsd SREL(48), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 0(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 16(%rsp)         /* c2 */

    movsd SREL(56), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 0(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 24(%rsp)          /* c3 */
    /* now: 0:tau 8:c1 16:c2 24:c3 ; plus SREL gives s0..s4,b1,b2,b3 at +24 */

    /* ===== right-face value ===== */
    movsd 8(%rsp), %xmm0
    mulsd .LC01(%rip), %xmm0     /* w1r */
    movsd 16(%rsp), %xmm1
    mulsd .LC06(%rip), %xmm1     /* w2 */
    movsd 24(%rsp), %xmm2
    mulsd .LC03(%rip), %xmm2     /* w3r */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3            /* normr */

    movsd SREL(0), %xmm4
    mulsd .LTWO(%rip), %xmm4
    movsd SREL(8), %xmm5
    mulsd .LSEVEN(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd SREL(16), %xmm5
    mulsd .LELEVEN(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4    /* poly_r1 */

    movsd SREL(8), %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5
    movsd SREL(16), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd SREL(24), %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5    /* poly_r2 */

    movsd SREL(16), %xmm6
    mulsd .LTWO(%rip), %xmm6
    movsd SREL(24), %xmm7
    mulsd .LFIVE(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd SREL(32), %xmm7
    subsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6    /* poly_r3 */

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0              /* right raw */

    movsd SREL(16), %xmm1          /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm15, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 32(%rsp)            /* right mixed (overwrites nothing needed) */

    /* ===== left-face value ===== */
    movsd 8(%rsp), %xmm0
    mulsd .LC03(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd .LC06(%rip), %xmm1
    movsd 24(%rsp), %xmm2
    mulsd .LC01(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3               /* norml */

    movsd SREL(0), %xmm4
    xorpd .LSIGNMASK(%rip), %xmm4
    movsd SREL(8), %xmm5
    mulsd .LFIVE(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd SREL(16), %xmm5
    mulsd .LTWO(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4     /* poly_l1 */

    movsd SREL(8), %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd SREL(16), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd SREL(24), %xmm6
    subsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5      /* poly_l2 */

    movsd SREL(16), %xmm6
    mulsd .LELEVEN(%rip), %xmm6
    movsd SREL(24), %xmm7
    mulsd .LSEVEN(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd SREL(32), %xmm7
    mulsd .LTWO(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6      /* poly_l3 */

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0                /* left raw */

    movsd SREL(16), %xmm1            /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm15, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    /* xmm2 = left mixed */

    movsd 32(%rsp), %xmm13     /* right mixed */
    movsd %xmm2, %xmm14          /* left mixed */

    /* monotonic check */
    movsd SREL(16), %xmm1         /* s2 */
    movsd %xmm13, %xmm3
    subsd %xmm1, %xmm3              /* right - s2 */
    movsd %xmm1, %xmm4
    subsd %xmm14, %xmm4              /* s2 - left */
    mulsd %xmm4, %xmm3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .recon_skipmono
    movsd %xmm1, %xmm13
    movsd %xmm1, %xmm14
.recon_skipmono:

    add $64, %rsp     /* pop all the local temp space (24+40) used in this var iter */

    /* clamp density (var0) / pressure (var4) */
    cmp $0, %r11
    je .recon_clamp_dens
    cmp $4, %r11
    je .recon_clamp_pres
    jmp .recon_store_values

.recon_clamp_dens:
    movsd 8(%rbp), %xmm5          /* smalldens */
    maxsd %xmm5, %xmm13
    maxsd %xmm5, %xmm14
    jmp .recon_store_values

.recon_clamp_pres:
    movsd 16(%rbp), %xmm5          /* smallpres */
    maxsd %xmm5, %xmm13
    maxsd %xmm5, %xmm14
    jmp .recon_store_values

.recon_store_values:
    mov %rcx, %rax
    imul $7, %rax, %rax
    add %r11, %rax
    movsd %xmm13, (%r9,%rax,8)
    movsd %xmm14, (%r10,%rax,8)

    add $1, %r11
    jmp .recon_vloop
.recon_vdone:
    add $1, %rcx
    jmp .recon_cloop
.recon_done:

    /* ---------- STEP 3 + 4: faces f=0..n ---------- */
    /* r9 = rec_r base, r10 = rec_l base still valid (not clobbered since) */
    xor %rcx, %rcx                /* f */
.face_loop:
    cmp %r12, %rcx
    jg .face_done

    /* leftidx = f, rightidx = f+1 */
    mov %rcx, %rax
    imul $7, %rax, %rax
    lea (%r9,%rax,8), %rdi         /* left state ptr (rec_r[f]) */

    mov %rcx, %rdx
    add $1, %rdx
    imul $7, %rdx, %rdx
    lea (%r10,%rdx,8), %rdx          /* right state ptr (rec_l[f+1]) */

    movsd 0(%rdi), %xmm1    /* rhoL */
    movsd 8(%rdi), %xmm2    /* uL */
    movsd 16(%rdi), %xmm3   /* vL */
    movsd 24(%rdi), %xmm4   /* wL */
    movsd 32(%rdi), %xmm5   /* pL */
    movsd 40(%rdi), %xmm6   /* gammaL */
    movsd 48(%rdi), %xmm0   /* eL */

    movsd 0(%rdx), %xmm7    /* rhoR */
    movsd 8(%rdx), %xmm8    /* uR */
    movsd 16(%rdx), %xmm9   /* vR */
    movsd 24(%rdx), %xmm10  /* wR */
    movsd 32(%rdx), %xmm11  /* pR */
    movsd 40(%rdx), %xmm12  /* gammaR */

    /* spill everything to stack: fixed layout */
    sub $256, %rsp
    movsd %xmm1, 0(%rsp)    /* rhoL */
    movsd %xmm2, 8(%rsp)    /* uL */
    movsd %xmm3, 16(%rsp)   /* vL */
    movsd %xmm4, 24(%rsp)   /* wL */
    movsd %xmm5, 32(%rsp)   /* pL */
    movsd %xmm6, 40(%rsp)   /* gammaL */
    movsd %xmm0, 48(%rsp)   /* eL */
    movsd %xmm7, 56(%rsp)   /* rhoR */
    movsd %xmm8, 64(%rsp)   /* uR */
    movsd %xmm9, 72(%rsp)   /* vR */
    movsd %xmm10, 80(%rsp)  /* wR */
    movsd %xmm11, 88(%rsp)  /* pR */
    movsd %xmm12, 96(%rsp)  /* gammaR */
    movsd 48(%rdx), %xmm0
    movsd %xmm0, 104(%rsp)  /* eR */

    /* check min(rhoL,rhoR,pL,pR) < tiny */
    movsd 0(%rsp), %xmm13
    minsd 56(%rsp), %xmm13
    minsd 32(%rsp), %xmm13
    minsd 88(%rsp), %xmm13
    movsd 0(%rbp), %xmm14     /* tiny */
    comisd %xmm14, %xmm13
    jb .face_zeroflux

    /* sound speeds */
    movsd 40(%rsp), %xmm13
    mulsd 32(%rsp), %xmm13
    divsd 0(%rsp), %xmm13
    sqrtsd %xmm13, %xmm13     /* aL */
    movsd %xmm13, 112(%rsp)

    movsd 96(%rsp), %xmm13
    mulsd 88(%rsp), %xmm13
    divsd 56(%rsp), %xmm13
    sqrtsd %xmm13, %xmm13      /* aR */
    movsd %xmm13, 120(%rsp)

    /* SL = min(uL-aL,uR-aR), SR = max(uL+aL,uR+aR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0      /* uL-aL */
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1       /* uR-aR */
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)        /* SL */

    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)         /* SR */

    /* EL,ER */
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 0(%rsp), %xmm1
    mulsd .LHALF(%rip), %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 144(%rsp)          /* EL */

    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    mulsd .LHALF(%rip), %xmm1
    addsd 104(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)            /* ER */

    /* consL: 0 rhoL,1 rhoL*uL,2 rhoL*vL,3 rhoL*wL,4 EL -> store at 160.. */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)           /* consL4 */

    /* consR -> store at 200.. */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)            /* consR4 */

    /* fluxes L -> 240.. ; need more stack */
    sub $160, %rsp
#define OLD(x) (x+160)(%rsp)
    /* fL */
    movsd OLD(160), %xmm0
    mulsd OLD(8), %xmm0
    movsd %xmm0, 0(%rsp)             /* fL0 */
    movsd OLD(168), %xmm0
    mulsd OLD(8), %xmm0
    addsd OLD(32), %xmm0
    movsd %xmm0, 8(%rsp)              /* fL1 */
    movsd OLD(176), %xmm0
    mulsd OLD(8), %xmm0
    movsd %xmm0, 16(%rsp)              /* fL2 */
    movsd OLD(184), %xmm0
    mulsd OLD(8), %xmm0
    movsd %xmm0, 24(%rsp)               /* fL3 */
    movsd OLD(144), %xmm0
    addsd OLD(32), %xmm0
    mulsd OLD(8), %xmm0
    movsd %xmm0, 32(%rsp)                /* fL4 */

    /* fR */
    movsd OLD(200), %xmm0
    mulsd OLD(64), %xmm0
    movsd %xmm0, 40(%rsp)                 /* fR0 */
    movsd OLD(208), %xmm0
    mulsd OLD(64), %xmm0
    addsd OLD(88), %xmm0
    movsd %xmm0, 48(%rsp)                  /* fR1 */
    movsd OLD(216), %xmm0
    mulsd OLD(64), %xmm0
    movsd %xmm0, 56(%rsp)                   /* fR2 */
    movsd OLD(224), %xmm0
    mulsd OLD(64), %xmm0
    movsd %xmm0, 64(%rsp)                    /* fR3 */
    movsd OLD(152), %xmm0
    addsd OLD(88), %xmm0
    mulsd OLD(64), %xmm0
    movsd %xmm0, 72(%rsp)                     /* fR4 */

    /* now: current rsp block (80 bytes used: 0..79) holds fL0..fL4,fR0..fR4
       OLD(x) gives access to everything from before (rhoL..SL,SR,EL,ER,consL,consR) */

    /* decide hybrid+shock vs riemann-exact(HLLC) */
    mov 32(%rbp), %rax        /* hybrid */
    test %rax, %rax
    jz .face_hllc

    mov (%r14,%rcx,8), %r8
    lea 1(%rcx), %rax
    mov (%r14,%rax,8), %r9
    or %r9, %r8
    test %r8, %r8
    jz .face_hllc

.face_hll:
    movsd OLD(128), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .face_hll_useL            /* SL>0 */

    movsd OLD(136), %xmm0       /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hll_useR             /* SR<0 */

    /* general combo */
    movsd OLD(128), %xmm8        /* SL */
    movsd OLD(136), %xmm9         /* SR */
    movsd %xmm9, %xmm10
    subsd %xmm8, %xmm10            /* SR-SL */
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11              /* SR*SL */

    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10

    /* k=0: fL0 at 0(%rsp), fR0 at 40(%rsp), consL0 OLD(160), consR0 OLD(200) */
    movsd 0(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd OLD(200), %xmm1
    subsd OLD(160), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 0(%r10)

    movsd 8(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd OLD(208), %xmm1
    subsd OLD(168), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 8(%r10)

    movsd 16(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd OLD(216), %xmm1
    subsd OLD(176), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 16(%r10)

    movsd 24(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd OLD(224), %xmm1
    subsd OLD(184), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 24(%r10)

    movsd 32(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd OLD(232), %xmm1
    subsd OLD(192), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hll_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hll_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hllc:
    movsd OLD(128), %xmm0        /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .face_hllc_useL            /* SL>=0 */

    movsd OLD(136), %xmm0         /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hllc_useR               /* SR<0 */

    /* mL = rhoL*(SL-uL) ; mR = rhoR*(SR-uR) */
    movsd OLD(128), %xmm2          /* SL */
    subsd OLD(8), %xmm2              /* SL-uL */
    mulsd OLD(0), %xmm2                /* mL */
    movsd %xmm2, 80(%rsp)

    movsd OLD(136), %xmm3            /* SR */
    subsd OLD(64), %xmm3               /* SR-uR */
    mulsd OLD(56), %xmm3                 /* mR */
    movsd %xmm3, 88(%rsp)

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd 88(%rsp), %xmm1
    mulsd OLD(64), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd OLD(8), %xmm2
    subsd %xmm2, %xmm1
    addsd OLD(32), %xmm1
    subsd OLD(88), %xmm1
    movsd 88(%rsp), %xmm2
    subsd 80(%rsp), %xmm2
    divsd %xmm2, %xmm1                   /* qs */
    movsd %xmm1, 96(%rsp)

    /* ps = mL*(qs-uL)+pL */
    movsd 96(%rsp), %xmm2
    subsd OLD(8), %xmm2
    mulsd 80(%rsp), %xmm2
    addsd OLD(32), %xmm2
    movsd %xmm2, 104(%rsp)                 /* ps */

    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jae .face_hllc_left

.face_hllc_right_branch:
    movsd OLD(136), %xmm0          /* S = SR */
    movsd %xmm0, 112(%rsp)
    movsd OLD(56), %xmm0            /* rho */
    movsd %xmm0, 120(%rsp)
    movsd OLD(64), %xmm0             /* u */
    movsd %xmm0, 128(%rsp)
    movsd OLD(72), %xmm0              /* v */
    movsd %xmm0, 136(%rsp)
    movsd OLD(80), %xmm0               /* w */
    movsd %xmm0, 144(%rsp)
    movsd OLD(88), %xmm0                /* p */
    movsd %xmm0, 152(%rsp)
    movsd OLD(232), %xmm0                 /* consE */
    movsd %xmm0, 160(%rsp)
    movsd OLD(200), %xmm0                  /* cons0 */
    movsd %xmm0, 168(%rsp)
    movsd OLD(208), %xmm0                   /* cons1 */
    movsd %xmm0, 176(%rsp)
    movsd OLD(216), %xmm0                    /* cons2 */
    movsd %xmm0, 184(%rsp)
    movsd OLD(224), %xmm0                     /* cons3 */
    movsd %xmm0, 192(%rsp)
    movsd 40(%rsp), %xmm0                      /* f0 */
    movsd %xmm0, 200(%rsp)
    movsd 48(%rsp), %xmm0                       /* f1 */
    movsd %xmm0, 208(%rsp)
    movsd 56(%rsp), %xmm0                        /* f2 */
    movsd %xmm0, 216(%rsp)
    movsd 64(%rsp), %xmm0                         /* f3 */
    movsd %xmm0, 224(%rsp)
    movsd 72(%rsp), %xmm0                          /* f4 */
    movsd %xmm0, 232(%rsp)
    jmp .face_hllc_common

.face_hllc_left:
    movsd OLD(128), %xmm0           /* S = SL */
    movsd %xmm0, 112(%rsp)
    movsd OLD(0), %xmm0               /* rho */
    movsd %xmm0, 120(%rsp)
    movsd OLD(8), %xmm0                /* u */
    movsd %xmm0, 128(%rsp)
    movsd OLD(16), %xmm0                 /* v */
    movsd %xmm0, 136(%rsp)
    movsd OLD(24), %xmm0                  /* w */
    movsd %xmm0, 144(%rsp)
    movsd OLD(32), %xmm0                   /* p */
    movsd %xmm0, 152(%rsp)
    movsd OLD(192), %xmm0                    /* consE */
    movsd %xmm0, 160(%rsp)
    movsd OLD(160), %xmm0                     /* cons0 */
    movsd %xmm0, 168(%rsp)
    movsd OLD(168), %xmm0                      /* cons1 */
    movsd %xmm0, 176(%rsp)
    movsd OLD(176), %xmm0                       /* cons2 */
    movsd %xmm0, 184(%rsp)
    movsd OLD(184), %xmm0                        /* cons3 */
    movsd %xmm0, 192(%rsp)
    movsd 0(%rsp), %xmm0                          /* f0 */
    movsd %xmm0, 200(%rsp)
    movsd 8(%rsp), %xmm0                           /* f1 */
    movsd %xmm0, 208(%rsp)
    movsd 16(%rsp), %xmm0                           /* f2 */
    movsd %xmm0, 216(%rsp)
    movsd 24(%rsp), %xmm0                            /* f3 */
    movsd %xmm0, 224(%rsp)
    movsd 32(%rsp), %xmm0                             /* f4 */
    movsd %xmm0, 232(%rsp)

.face_hllc_common:
    /* k = S-u ; d = S-qs */
    movsd 112(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    subsd %xmm1, %xmm0                 /* k */
    movsd 112(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    subsd %xmm2, %xmm1                   /* d */

    /* rk = rho*k/d */
    movsd 120(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2                     /* rk */

    movsd %xmm2, %xmm3
    mulsd 96(%rsp), %xmm3                     /* star1 = rk*qs */
    movsd %xmm2, %xmm4
    mulsd 136(%rsp), %xmm4                     /* star2 = rk*v */
    movsd %xmm2, %xmm5
    mulsd 144(%rsp), %xmm5                      /* star3 = rk*w */

    movsd 160(%rsp), %xmm6                       /* consE */
    mulsd %xmm0, %xmm6                             /* consE*k */
    movsd 104(%rsp), %xmm7                          /* ps */
    mulsd 96(%rsp), %xmm7                            /* ps*qs */
    addsd %xmm7, %xmm6
    movsd 152(%rsp), %xmm7                            /* p */
    mulsd 128(%rsp), %xmm7                              /* p*u */
    subsd %xmm7, %xmm6
    divsd %xmm1, %xmm6                                    /* star4 */

    /* flux = f + S*(star - cons) */
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 112(%rsp), %xmm15               /* S */

    movsd %xmm2, %xmm0
    subsd 168(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r10)

    movsd %xmm3, %xmm0
    subsd 176(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r10)

    movsd %xmm4, %xmm0
    subsd 184(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r10)

    movsd %xmm5, %xmm0
    subsd 192(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r10)

    movsd %xmm6, %xmm0
    subsd 160(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hllc_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hllc_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_zeroflux:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)
    add $256, %rsp
    jmp .face_viscosity

.face_restore:
    add $160, %rsp
    add $256, %rsp

.face_viscosity:
    movsd 24(%rbp), %xmm0     /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .face_next

    /* cell A = f-1 -> array index (f-1)+3 = f+2 ; cell B = f -> f+3 */
    mov %rcx, %rax
    add $2, %rax
    imul $Q_STRIDE, %rax, %rax
    lea (%r13,%rax), %rdi

    mov %rcx, %rax
    add $3, %rax
    imul $Q_STRIDE, %rax, %rax
    lea (%r13,%rax), %rdx

    movsd 8(%rdi), %xmm2    /* uA */
    movsd 8(%rdx), %xmm3     /* uB */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4         /* nu */

    movsd 0(%rdi), %xmm5     /* rhoA */
    movsd 16(%rdi), %xmm6      /* vA */
    movsd 24(%rdi), %xmm7       /* wA */
    movsd 48(%rdi), %xmm8        /* eA */

    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm5, %xmm9
    mulsd .LHALF(%rip), %xmm9
    addsd %xmm8, %xmm9              /* EA */

    movsd 0(%rdx), %xmm10      /* rhoB */
    movsd 16(%rdx), %xmm11       /* vB */
    movsd 24(%rdx), %xmm12        /* wB */
    movsd 48(%rdx), %xmm13         /* eB */

    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm10, %xmm14
    mulsd .LHALF(%rip), %xmm14
    addsd %xmm13, %xmm14             /* EB */

    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r8

    movsd %xmm5, %xmm1
    subsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    addsd 0(%r8), %xmm1
    movsd %xmm1, 0(%r8)

    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 8(%r8), %xmm1
    movsd %xmm1, 8(%r8)

    movsd %xmm5, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm11, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 16(%r8), %xmm1
    movsd %xmm1, 16(%r8)

    movsd %xmm5, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm12, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 24(%r8), %xmm1
    movsd %xmm1, 24(%r8)

    movsd %xmm9, %xmm1
    subsd %xmm14, %xmm1
    mulsd %xmm4, %xmm1
    addsd 32(%r8), %xmm1
    movsd %xmm1, 32(%r8)

.face_next:
    add $1, %rcx
    jmp .face_loop
.face_done:

    /* epilogue */
    mov 40(%rbp), %rax      /* buffer size */
    add %rax, %rsp
    add $64, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 16
.LABSMASK:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNMASK:     .quad 0x8000000000000000, 0x8000000000000000
.align 8
.LTINY99:       .double 1e-99
.LONE:          .double 1.0
.LHALF:         .double 0.5
.LTWO:          .double 2.0
.LTHREE:        .double 3.0
.LFOUR:         .double 4.0
.LFIVE:         .double 5.0
.LSEVEN:        .double 7.0
.LELEVEN:       .double 11.0
.LC1312:        .double 1.0833333333333333
.LQUARTER:      .double 0.25
.LEPS36:        .double 1e-36
.LC085:         .double 0.85
.LC075:         .double 0.75
.LC010INV:      .double 10.0
.LC050INV:      .double 2.0
.LC01:          .double 0.1
.LC06:          .double 0.6
.LC03:          .double 0.3
.LSIXTH:        .double 0.16666666666666666

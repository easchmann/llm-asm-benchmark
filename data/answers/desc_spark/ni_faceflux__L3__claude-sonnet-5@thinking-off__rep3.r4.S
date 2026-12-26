/* ni_faceflux - x86-64 SysV implementation
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function

#define Q_STRIDE 56   /* 7*8 */

/*
 * Register plan:
 *   r12 = n
 *   r13 = q
 *   r14 = shock
 *   r15 = flux
 *   rbx = count = n+2
 *   rbp = pointer to persistent area on stack
 *
 * Persistent area (pointed to by rbp):
 *   0  : tiny
 *   8  : smalldens
 *   16 : smallpres
 *   24 : cvisc
 *   32 : hybrid
 *   40 : buffer size (bytes) allocated for flat/rec_r/rec_l
 *   48 : flat base pointer
 *   56 : rec_r base pointer
 *   64 : rec_l base pointer
 */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    sub $96, %rsp
    mov %rsp, %rbp

    movsd %xmm0, 0(%rbp)     /* tiny */
    movsd %xmm1, 8(%rbp)     /* smalldens */
    movsd %xmm2, 16(%rbp)    /* smallpres */
    movsd %xmm3, 24(%rbp)    /* cvisc */
    mov %rcx, 32(%rbp)       /* hybrid */

    mov %rdi, %r12           /* n */
    mov %rsi, %r13           /* q */
    mov %rdx, %r14           /* shock */
    mov %r8,  %r15           /* flux */

    mov %r12, %rbx
    add $2, %rbx              /* count = n+2 */

    mov %rbx, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $-32, %rax
    mov %rax, 40(%rbp)        /* buffer size */
    sub %rax, %rsp

    mov %rsp, %rax
    mov %rax, 48(%rbp)        /* flat base */
    mov %rbx, %rdx
    shl $3, %rdx
    add %rax, %rdx
    mov %rdx, 56(%rbp)        /* rec_r base */
    mov %rbx, %rdx
    imul $56, %rdx, %rdx
    add 56(%rbp), %rdx
    mov %rdx, 64(%rbp)        /* rec_l base */

    /* ---------- STEP 1: flatten coefficient for c = -1 .. n ---------- */
    mov 48(%rbp), %r8          /* flat base */
    xor %rcx, %rcx             /* idx 0..count-1, c = idx-1 */
.flatten_loop:
    cmp %rbx, %rcx
    jge .flatten_done
    mov %rcx, %rax
    add $2, %rax                /* cell index for c: idx+2 */

    lea -2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm4      /* pressure c-2 */

    lea -1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm5      /* pressure c-1 */

    mov %rax, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %r9       /* r9 = &q[cell c] */
    movsd 32(%r9), %xmm10      /* pressure c */
    movsd 40(%r9), %xmm11      /* gamma c */
    movsd 8(%r9), %xmm12       /* xvel c */

    lea 1(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm7      /* pressure c+1 */
    movsd 8(%rdi), %xmm8       /* xvel c+1 */

    lea 2(%rax), %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r13,%rsi), %rdi
    movsd 32(%rdi), %xmm9      /* pressure c+2 */

    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .LABSMASK(%rip), %xmm0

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
    mov 48(%rbp), %r8           /* flat base */
    mov 56(%rbp), %r9           /* rec_r base */
    mov 64(%rbp), %r10          /* rec_l base */

    xor %rcx, %rcx
.recon_cloop:
    cmp %rbx, %rcx
    jge .recon_done
    mov %rcx, %rax
    add $2, %rax                  /* cell index base = c+3 */

    movsd (%r8,%rcx,8), %xmm0      /* coeff for this c */
    sub $8, %rsp
    movsd %xmm0, (%rsp)             /* coeff slot at offset 0 */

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

    /* per-variable block: 112 bytes
       0:s0 8:s1 16:s2 24:s3 32:s4 40:b1 48:b2 56:b3 64:tau 72:c1 80:c2 88:c3
       96:right_mixed 104:left_mixed
       coeff slot now at 112(%rsp) after this sub
    */
    sub $112, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd 0(%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    mulsd .LTWO(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 16(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5

    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm7
    mulsd .LTHREE(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5          /* b1 */
    movsd %xmm5, 40(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd 8(%rsp), %xmm6
    movsd 16(%rsp), %xmm7
    mulsd .LTWO(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 24(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC1312(%rip), %xmm6

    movsd 8(%rsp), %xmm7
    subsd 24(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LQUARTER(%rip), %xmm7
    addsd %xmm7, %xmm6          /* b2 */
    movsd %xmm6, 48(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd 16(%rsp), %xmm7
    movsd 24(%rsp), %xmm8
    mulsd .LTWO(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd 32(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC1312(%rip), %xmm7

    movsd 16(%rsp), %xmm8
    mulsd .LTHREE(%rip), %xmm8
    movsd 24(%rsp), %xmm9
    mulsd .LFOUR(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd 32(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LQUARTER(%rip), %xmm8
    addsd %xmm8, %xmm7          /* b3 */
    movsd %xmm7, 56(%rsp)

    /* tau = |b1-b3| */
    movsd 40(%rsp), %xmm8
    subsd 56(%rsp), %xmm8
    andpd .LABSMASK(%rip), %xmm8
    movsd %xmm8, 64(%rsp)        /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    movsd 40(%rsp), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 64(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 72(%rsp)       /* c1 */

    /* c2 */
    movsd 48(%rsp), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 64(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 80(%rsp)       /* c2 */

    /* c3 */
    movsd 56(%rsp), %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd 64(%rsp), %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10
    movsd %xmm10, 88(%rsp)       /* c3 */

    /* ===== right-face value ===== */
    movsd 72(%rsp), %xmm0
    mulsd .LC01(%rip), %xmm0     /* w1r */
    movsd 80(%rsp), %xmm1
    mulsd .LC06(%rip), %xmm1     /* w2 */
    movsd 88(%rsp), %xmm2
    mulsd .LC03(%rip), %xmm2     /* w3r */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3            /* normr */

    movsd 0(%rsp), %xmm4
    mulsd .LTWO(%rip), %xmm4
    movsd 8(%rsp), %xmm5
    mulsd .LSEVEN(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd 16(%rsp), %xmm5
    mulsd .LELEVEN(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4    /* poly_r1 */

    movsd 8(%rsp), %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5    /* poly_r2 */

    movsd 16(%rsp), %xmm6
    mulsd .LTWO(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd .LFIVE(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    subsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6    /* poly_r3 */

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0              /* right raw */

    movsd 16(%rsp), %xmm1          /* s2 */
    movsd %xmm0, %xmm2
    movsd 112(%rsp), %xmm9          /* coeff */
    mulsd %xmm9, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 96(%rsp)            /* right mixed */

    /* ===== left-face value ===== */
    movsd 72(%rsp), %xmm0
    mulsd .LC03(%rip), %xmm0
    movsd 80(%rsp), %xmm1
    mulsd .LC06(%rip), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd .LC01(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3               /* norml */

    movsd 0(%rsp), %xmm4
    xorpd .LSIGNMASK(%rip), %xmm4
    movsd 8(%rsp), %xmm5
    mulsd .LFIVE(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd 16(%rsp), %xmm5
    mulsd .LTWO(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4     /* poly_l1 */

    movsd 8(%rsp), %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5      /* poly_l2 */

    movsd 16(%rsp), %xmm6
    mulsd .LELEVEN(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd .LSEVEN(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    mulsd .LTWO(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6      /* poly_l3 */

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0                /* left raw */

    movsd 16(%rsp), %xmm1            /* s2 */
    movsd %xmm0, %xmm2
    movsd 112(%rsp), %xmm9            /* coeff */
    mulsd %xmm9, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 104(%rsp)             /* left mixed */

    /* monotonic check */
    movsd 16(%rsp), %xmm1         /* s2 */
    movsd 96(%rsp), %xmm3
    subsd %xmm1, %xmm3              /* right - s2 */
    movsd %xmm1, %xmm4
    movsd 104(%rsp), %xmm5
    subsd %xmm5, %xmm4              /* s2 - left */
    mulsd %xmm4, %xmm3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .recon_skipmono
    movsd %xmm1, 96(%rsp)
    movsd %xmm1, 104(%rsp)
.recon_skipmono:

    movsd 96(%rsp), %xmm13   /* right mixed result */
    movsd 104(%rsp), %xmm14   /* left mixed result */

    add $112, %rsp     /* free per-variable block; coeff slot back at 0(%rsp) */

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
    add $8, %rsp        /* free coeff slot */
    add $1, %rcx
    jmp .recon_cloop
.recon_done:

    /* ---------- STEP 3 + 4: faces f=0..n ---------- */
    /* rec_r/rec_l are indexed by c = -1..n i.e. idx = c+1 = 0..n+1.
       For face f (0<=f<=n): left state = right-face value of cell f-1  -> idx = (f-1)+1 = f
                              right state = left-face value of cell f   -> idx = f+1
    */
    mov 56(%rbp), %r9           /* rec_r base */
    mov 64(%rbp), %r10          /* rec_l base */
    xor %rcx, %rcx                /* f */
.face_loop:
    cmp %r12, %rcx
    jg .face_done

    mov %rcx, %rax
    imul $7, %rax, %rax
    lea (%r9,%rax,8), %rdi         /* left state ptr (rec_r[idx=f]) */

    mov %rcx, %rdx
    add $1, %rdx
    imul $7, %rdx, %rdx
    lea (%r10,%rdx,8), %rdx          /* right state ptr (rec_l[idx=f+1]) */

    /* ---- Fixed-size scratch block for this face: 320 bytes ----
       0   rhoL     8   uL      16  vL      24  wL
       32  pL       40  gammaL  48  eL      56  rhoR
       64  uR       72  vR      80  wR      88  pR
       96  gammaR   104 eR      112 aL      120 aR
       128 SL       136 SR      144 EL      152 ER
       160 consL0   168 consL1  176 consL2  184 consL3
       192 consL4   200 consR0  208 consR1  216 consR2
       224 consR3   232 consR4  240 fL0     248 fL1
       256 fL2      264 fL3     272 fL4     280 fR0
       288 fR1      296 fR2     304 fR3     312 fR4
    */
    sub $320, %rsp

    movsd 0(%rdi), %xmm1
    movsd %xmm1, 0(%rsp)      /* rhoL */
    movsd 8(%rdi), %xmm1
    movsd %xmm1, 8(%rsp)      /* uL */
    movsd 16(%rdi), %xmm1
    movsd %xmm1, 16(%rsp)     /* vL */
    movsd 24(%rdi), %xmm1
    movsd %xmm1, 24(%rsp)     /* wL */
    movsd 32(%rdi), %xmm1
    movsd %xmm1, 32(%rsp)     /* pL */
    movsd 40(%rdi), %xmm1
    movsd %xmm1, 40(%rsp)     /* gammaL */
    movsd 48(%rdi), %xmm1
    movsd %xmm1, 48(%rsp)     /* eL */

    movsd 0(%rdx), %xmm1
    movsd %xmm1, 56(%rsp)     /* rhoR */
    movsd 8(%rdx), %xmm1
    movsd %xmm1, 64(%rsp)     /* uR */
    movsd 16(%rdx), %xmm1
    movsd %xmm1, 72(%rsp)     /* vR */
    movsd 24(%rdx), %xmm1
    movsd %xmm1, 80(%rsp)     /* wR */
    movsd 32(%rdx), %xmm1
    movsd %xmm1, 88(%rsp)     /* pR */
    movsd 40(%rdx), %xmm1
    movsd %xmm1, 96(%rsp)     /* gammaR */
    movsd 48(%rdx), %xmm1
    movsd %xmm1, 104(%rsp)    /* eR */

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

    /* consL */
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

    /* consR */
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

    /* fL */
    movsd 160(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)             /* fL0 */
    movsd 168(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)              /* fL1 */
    movsd 176(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)              /* fL2 */
    movsd 184(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)               /* fL3 */
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)                /* fL4 */

    /* fR */
    movsd 200(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)                 /* fR0 */
    movsd 208(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)                  /* fR1 */
    movsd 216(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)                   /* fR2 */
    movsd 224(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)                    /* fR3 */
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)                     /* fR4 */

    /* decide hybrid+shock vs HLLC */
    mov 32(%rbp), %rax        /* hybrid */
    test %rax, %rax
    jz .face_hllc

    mov (%r14,%rcx,8), %r8
    lea 1(%rcx), %rax
    mov (%r14,%rax,8), %r9b_unused  /* placeholder removed below */
.face_hybrid_shock_check:
    mov (%r14,%rcx,8), %r8
    mov %rcx, %rax
    add $1, %rax
    mov (%r14,%rax,8), %rax
    or %rax, %r8
    test %r8, %r8
    jz .face_hllc

.face_hll:
    movsd 128(%rsp), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .face_hll_useL            /* SL>0 */

    movsd 136(%rsp), %xmm0       /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hll_useR             /* SR<0 */

    /* general combo: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 128(%rsp), %xmm8        /* SL */
    movsd 136(%rsp), %xmm9         /* SR */
    movsd %xmm9, %xmm10
    subsd %xmm8, %xmm10            /* SR-SL */
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11              /* SR*SL */

    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi

    movsd 240(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 0(%rsi)

    movsd 248(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 288(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 208(%rsp), %xmm1
    subsd 168(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 8(%rsi)

    movsd 256(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 296(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 216(%rsp), %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 16(%rsi)

    movsd 264(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 304(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 224(%rsp), %xmm1
    subsd 184(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 24(%rsi)

    movsd 272(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 312(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm1
    subsd 192(%rsp), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 32(%rsi)
    jmp .face_restore

.face_hll_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp .face_restore

.face_hll_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp .face_restore

.face_hllc:
    movsd 128(%rsp), %xmm0        /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .face_hllc_useL            /* SL>=0 */

    movsd 136(%rsp), %xmm0         /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hllc_useR               /* SR<0 */

    /* ---- general HLLC case ----
       Extra scratch block (relative to new rsp after sub): 64 bytes
       0: mL   8: mR   16: qs   24: ps   32: S   40: side(0=L,1=R)
       48: k   56: d
       The big 320-byte face block is now at offset+64 relative to this rsp.
    */
    sub $64, %rsp
#define FB 64   /* offset to big face block from here */

    movsd FB+128(%rsp), %xmm2      /* SL */
    movsd %xmm2, %xmm3
    subsd FB+8(%rsp), %xmm3          /* SL-uL */
    mulsd FB+0(%rsp), %xmm3            /* mL */
    movsd %xmm3, 0(%rsp)

    movsd FB+136(%rsp), %xmm4        /* SR */
    movsd %xmm4, %xmm5
    subsd FB+64(%rsp), %xmm5           /* SR-uR */
    mulsd FB+56(%rsp), %xmm5             /* mR */
    movsd %xmm5, 8(%rsp)

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd 8(%rsp), %xmm1
    mulsd FB+64(%rsp), %xmm1
    movsd 0(%rsp), %xmm2
    mulsd FB+8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd FB+32(%rsp), %xmm1
    subsd FB+88(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    subsd 0(%rsp), %xmm2
    divsd %xmm2, %xmm1                   /* qs */
    movsd %xmm1, 16(%rsp)

    /* ps = mL*(qs-uL)+pL */
    movsd 16(%rsp), %xmm2
    subsd FB+8(%rsp), %xmm2
    mulsd 0(%rsp), %xmm2
    addsd FB+32(%rsp), %xmm2
    movsd %xmm2, 24(%rsp)                 /* ps */

    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jae .face_hllc_qs_left

    /* choose right side, S = SR */
    movsd FB+136(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)        /* S */
    movq $1, 40(%rsp)             /* side = R */
    jmp .face_hllc_compute

.face_hllc_qs_left:
    movsd FB+128(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)        /* S */
    movq $0, 40(%rsp)             /* side = L */

.face_hllc_compute:
    /* k = S - u(side), d = S - qs */
    mov 40(%rsp), %rax
    test %rax, %rax
    jnz .face_hllc_k_right
    movsd 32(%rsp), %xmm0
    subsd FB+8(%rsp), %xmm0        /* k = S - uL */
    jmp .face_hllc_k_done
.face_hllc_k_right:
    movsd 32(%rsp), %xmm0
    subsd FB+64(%rsp), %xmm0       /* k = S - uR */
.face_hllc_k_done:
    movsd %xmm0, 48(%rsp)          /* k */

    movsd 32(%rsp), %xmm1
    subsd 16(%rsp), %xmm1           /* d = S - qs */
    movsd %xmm1, 56(%rsp)            /* d */

    /* rho for side */
    mov 40(%rsp), %rax
    test %rax, %rax
    jnz .face_hllc_rho_right
    movsd FB+0(%rsp), %xmm2         /* rhoL */
    jmp .face_hllc_rho_done
.face_hllc_rho_right:
    movsd FB+56(%rsp), %xmm2         /* rhoR */
.face_hllc_rho_done:
    /* star0 = rho*k/d */
    movsd %xmm2, %xmm3
    mulsd 48(%rsp), %xmm3
    divsd 56(%rsp), %xmm3
    /* reuse 0(%rsp) [mL, no longer needed] for star0 */
    movsd %xmm3, 0(%rsp)

    /* star1 = star0 * qs */
    movsd %xmm3, %xmm4
    mulsd 16(%rsp), %xmm4
    movsd %xmm4, 8(%rsp)             /* reuse mR slot for star1 */

    /* v,w for side */
    mov 40(%rsp), %rax
    test %rax, %rax
    jnz .face_hllc_vw_right
    movsd FB+16(%rsp), %xmm5   /* vL */
    movsd FB+24(%rsp), %xmm6    /* wL */
    jmp .face_hllc_vw_done
.face_hllc_vw_right:
    movsd FB+72(%rsp), %xmm5    /* vR */
    movsd FB+80(%rsp), %xmm6     /* wR */
.face_hllc_vw_done:
    mulsd 48(%rsp), %xmm5
    divsd 56(%rsp), %xmm5
    /* star2: store in a fresh slot - extend scratch by writing past used area is unsafe;
       use xmm15 to hold star2, xmm14 for star3, xmm13 for star4 (no longer need source regs) */
    movsd %xmm5, %xmm15               /* star2 */

    mulsd 48(%rsp), %xmm6
    divsd 56(%rsp), %xmm6
    movsd %xmm6, %xmm14                /* star3 */

    /* star4 = (consE*k + ps*qs - p*u)/d */
    mov 40(%rsp), %rax
    test %rax, %rax
    jnz .face_hllc_e_right
    movsd FB+192(%rsp), %xmm7   /* consL4 */
    movsd FB+32(%rsp), %xmm8     /* pL */
    movsd FB+8(%rsp), %xmm9       /* uL */
    jmp .face_hllc_e_done
.face_hllc_e_right:
    movsd FB+232(%rsp), %xmm7   /* consR4 */
    movsd FB+88(%rsp), %xmm8     /* pR */
    movsd FB+64(%rsp), %xmm9      /* uR */
.face_hllc_e_done:
    mulsd 48(%rsp), %xmm7          /* consE*k */
    movsd 24(%rsp), %xmm10
    mulsd 16(%rsp), %xmm10            /* ps*qs */
    addsd %xmm10, %xmm7
    mulsd %xmm9, %xmm8                 /* p*u */
    subsd %xmm8, %xmm7
    divsd 56(%rsp), %xmm7
    movsd %xmm7, %xmm13                /* star4 */

    /* now flux = sideflux + S*(star - cons) */
    movsd 0(%rsp), %xmm1   /* star0 */
    movsd 8(%rsp), %xmm2    /* star1 */
    /* star2 in xmm15, star3 in xmm14, star4 in xmm13 */

    mov 40(%rsp), %rax
    test %rax, %rax
    jnz .face_hllc_final_right

    /* left side */
    movsd 32(%rsp), %xmm0      /* S = SL */
    movsd FB+160(%rsp), %xmm3  /* consL0 */
    subsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    addsd FB+240(%rsp), %xmm1    /* + fL0 */

    movsd FB+168(%rsp), %xmm3   /* consL1 */
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd FB+248(%rsp), %xmm2    /* + fL1 */

    movsd FB+176(%rsp), %xmm3    /* consL2 */
    subsd %xmm3, %xmm15
    mulsd %xmm0, %xmm15
    addsd FB+256(%rsp), %xmm15    /* + fL2 */

    movsd FB+184(%rsp), %xmm3    /* consL3 */
    subsd %xmm3, %xmm14
    mulsd %xmm0, %xmm14
    addsd FB+264(%rsp), %xmm14     /* + fL3 */

    movsd FB+192(%rsp), %xmm3     /* consL4 */
    subsd %xmm3, %xmm13
    mulsd %xmm0, %xmm13
    addsd FB+272(%rsp), %xmm13      /* + fL4 */
    jmp .face_hllc_store_result

.face_hllc_final_right:
    movsd 32(%rsp), %xmm0      /* S = SR */
    movsd FB+200(%rsp), %xmm3  /* consR0 */
    subsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    addsd FB+280(%rsp), %xmm1

    movsd FB+208(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd FB+288(%rsp), %xmm2

    movsd FB+216(%rsp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm0, %xmm15
    addsd FB+296(%rsp), %xmm15

    movsd FB+224(%rsp), %xmm3
    subsd %xmm3, %xmm14
    mulsd %xmm0, %xmm14
    addsd FB+304(%rsp), %xmm14

    movsd FB+232(%rsp), %xmm3
    subsd %xmm3, %xmm13
    mulsd %xmm0, %xmm13
    addsd FB+312(%rsp), %xmm13

.face_hllc_store_result:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    movsd %xmm1, 0(%rsi)
    movsd %xmm2, 8(%rsi)
    movsd %xmm15, 16(%rsi)
    movsd %xmm14, 24(%rsi)
    movsd %xmm13, 32(%rsi)

#undef FB
    add $64, %rsp
    jmp .face_restore

.face_hllc_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp .face_restore

.face_hllc_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 0(%rsi)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 8(%rsi)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 16(%rsi)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 24(%rsi)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 32(%rsi)
    jmp .face_restore

.face_zeroflux:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rsi
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsi)
    movsd %xmm0, 8(%rsi)
    movsd %xmm0, 16(%rsi)
    movsd %xmm0, 24(%rsi)
    movsd %xmm0, 32(%rsi)
    add $320, %rsp
    jmp .face_viscosity

.face_restore:
    add $320, %rsp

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
    add $96, %rsp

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

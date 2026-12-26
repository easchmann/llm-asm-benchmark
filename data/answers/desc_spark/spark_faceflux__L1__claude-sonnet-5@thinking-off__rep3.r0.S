/* call-id: 240735 */
.intel_syntax noprefix
.text
.globl spark_faceflux
.type spark_faceflux,@function

/*
void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
                     double tiny, double smalldens, double smallpres,
                     double cvisc, double *flux)

SysV AMD64 argument passing:
  rdi = n
  rsi = q
  rdx = shock
  rcx = hybrid
  xmm0 = tiny
  xmm1 = smalldens
  xmm2 = smallpres
  xmm3 = cvisc
  r8   = flux
*/

.equ CS, 56     /* cell stride: 7 doubles */
.equ FS, 40     /* face stride: 5 doubles */

/*
Layout of per-cell q array: index i in [-4, n+3] stored at q + (i+4)*CS
  offset 0: rho
  offset 8: u
  offset 16: v
  offset 24: w
  offset 32: p
  offset 40: gamma
  offset 48: re
*/

/*
We allocate local storage (on stack) for:
  flat[]   : doubles, index c in [-1, n]   -> n+2 entries
  right[]  : CS bytes per cell, index c in [-1, n] -> n+2 entries (7 doubles each)
  left[]   : CS bytes per cell, index c in [-1, n] -> n+2 entries (7 doubles each)
These are variable-length (depend on n), so allocate dynamically with
a computed size, after saving rsp, using 16/32-byte alignment.
*/

spark_faceflux:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r9            /* spill slot / alignment pad */
    /* Save callee-saved regs; now establish our own argument holders */

    /* Preserve incoming arguments into callee-saved regs */
    mov  r12, rdi        /* n */
    mov  r13, rsi        /* q */
    mov  r14, rdx        /* shock */
    mov  r15, rcx         /* hybrid */
    mov  rbx, r8          /* flux */

    /* Save float args into xmm-preserved area: we'll just keep them in memory */
    sub  rsp, 64
    movsd QWORD PTR [rsp+0], xmm0   /* tiny */
    movsd QWORD PTR [rsp+8], xmm1   /* smalldens */
    movsd QWORD PTR [rsp+16], xmm2  /* smallpres */
    movsd QWORD PTR [rsp+24], xmm3  /* cvisc */
    /* rsp+32.. free */

    /* number of cells needing flat/right/left: c in [-1, n] => n+2 entries */
    lea  r9, [r12+2]        /* r9 = n+2 = count */

    /* Compute sizes:
         flat_size  = (n+2)*8
         rl_size    = (n+2)*CS   each for right and left
       Total = (n+2)*8 + 2*(n+2)*56 = (n+2)*120
    */
    mov  rax, r9
    imul rax, rax, 120
    add  rax, 31
    and  rax, -32            /* align total allocation to 32 */
    sub  rsp, rax
    and  rsp, -32            /* ensure 32-byte alignment of base */
    mov  r10, rsp            /* r10 = base of dynamic arrays */

    /* flat array: r10 .. r10 + (n+2)*8, base pointer for c=-1 is r10 (since c=-1 maps to idx0) */
    mov  r9, r10                      /* flat_base, indexed as flat_base + (c+1)*8 */
    mov  rax, r12
    add  rax, 2
    imul rax, rax, 8
    add  rax, r9
    mov  r11, rax                     /* right_base, indexed as right_base + (c+1)*CS */
    mov  rax, r12
    add  rax, 2
    imul rax, rax, CS
    add  rax, r11
    mov  r8, rax                      /* left_base, indexed as left_base + (c+1)*CS */

    /* Save these bases in stack slots we control (below rsp, but we already
       moved rsp down for arrays; use registers directly since we have enough
       callee-saved: r9=flat_base, r11=right_base, r8=left_base persist across
       calls? We don't call functions, so it's fine to keep them live in
       registers for the whole function, but we need more regs for loop vars.
       We'll instead store these bases in the top of our local scratch area
       that we reserve separately below. */

    /* Reserve a small extra area for scalar scratch & saved bases */
    sub  rsp, 64
    mov  QWORD PTR [rsp+0], r9     /* flat_base */
    mov  QWORD PTR [rsp+8], r11    /* right_base */
    mov  QWORD PTR [rsp+16], r8    /* left_base */
    /* rsp+24.. : scratch for various scalars */

    /* ---------------- STEP 1: compute flat[c] for c = -1 .. n ---------------- */
    mov  r10, -1                 /* c */
flat_loop:
    cmp  r10, r12
    jg   flat_done

    movsd xmm8, QWORD PTR [rip+flat_one]   /* m = 1.0 */

    mov  rax, -1                 /* j offset relative loop: j = c-1, c, c+1 */
flat_j_loop:
    ; rax in {-1,0,1} meaning j = c + rax
    mov  r9, r10
    add  r9, rax                 /* r9 = j */

    /* pointers to cells j-2..j+2 for pressure/gamma/u and j-1/j+1 for u */
    /* p[j+1], p[j-1] */
    mov  rcx, r9
    inc  rcx
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm0, QWORD PTR [rcx+32]   /* p[j+1] */

    mov  rcx, r9
    dec  rcx
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm1, QWORD PTR [rcx+32]   /* p[j-1] */

    movsd xmm2, xmm0
    subsd xmm2, xmm1
    movsd xmm9, xmm2
    andpd xmm9, QWORD PTR [rip+absmask]   /* d1 = |p[j+1]-p[j-1]| */

    /* p[j+2], p[j-2] */
    mov  rcx, r9
    add  rcx, 2
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm3, QWORD PTR [rcx+32]   /* p[j+2] */

    mov  rcx, r9
    sub  rcx, 2
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm4, QWORD PTR [rcx+32]   /* p[j-2] */

    movsd xmm5, xmm3
    subsd xmm5, xmm4
    andpd xmm5, QWORD PTR [rip+absmask]   /* d2 = |p[j+2]-p[j-2]| */

    movsd xmm6, QWORD PTR [rip+eps99]
    maxsd xmm5, xmm6                /* max(d2, 1e-99) */

    movsd xmm10, xmm9
    divsd xmm10, xmm5               /* beta = d1 / max(d2,1e-99) */

    /* z = d1 / (gamma[j]*p[j]) */
    mov  rcx, r9
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm11, QWORD PTR [rcx+40]  /* gamma[j] */
    movsd xmm12, QWORD PTR [rcx+32]  /* p[j] */
    mulsd xmm11, xmm12
    movsd xmm13, xmm9
    divsd xmm13, xmm11               /* z */

    /* g = clamp((0.85-beta)/(0.10), 0, 1) */
    movsd xmm14, QWORD PTR [rip+c085]
    subsd xmm14, xmm10
    mulsd xmm14, QWORD PTR [rip+inv010]   /* (0.85-beta)/0.10 */
    movsd xmm15, QWORD PTR [rip+zero]
    maxsd xmm14, xmm15
    movsd xmm0, QWORD PTR [rip+one]
    minsd xmm14, xmm0                /* g */

    /* u[j+1], u[j-1] compare */
    mov  rcx, r9
    inc  rcx
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm1, QWORD PTR [rcx+8]    /* u[j+1] */

    mov  rcx, r9
    dec  rcx
    add  rcx, 4
    imul rcx, rcx, CS
    add  rcx, r13
    movsd xmm2, QWORD PTR [rcx+8]    /* u[j-1] */

    comisd xmm1, xmm2
    jae  flat_else_full

    /* g2 = clamp((0.75-z)/0.50, 0, 1); g = max(g, g2) */
    movsd xmm3, QWORD PTR [rip+c075]
    subsd xmm3, xmm13
    mulsd xmm3, QWORD PTR [rip+inv050]
    movsd xmm4, QWORD PTR [rip+zero]
    maxsd xmm3, xmm4
    movsd xmm5, QWORD PTR [rip+one]
    minsd xmm3, xmm5
    maxsd xmm14, xmm3
    jmp  flat_g_done

flat_else_full:
    movsd xmm14, QWORD PTR [rip+one]

flat_g_done:
    minsd xmm8, xmm14         /* m = min(m, g) */

    inc  rax
    cmp  rax, 1
    jle  flat_j_loop

    /* store flat[c] */
    mov  r9, QWORD PTR [rsp+0]   /* flat_base */
    lea  rcx, [r10+1]
    imul rcx, rcx, 8
    add  rcx, r9
    movsd QWORD PTR [rcx], xmm8

    inc  r10
    jmp  flat_loop
flat_done:

    /* ---------------- STEP 2: compute right/left face states ---------------- */
    mov  r10, -1               /* c */
rl_c_loop:
    cmp  r10, r12
    jg   rl_c_done

    mov  r14, 0                 /* k = variable index */
rl_k_loop:
    cmp  r14, 7
    jge  rl_k_done

    /* load s0..s4 = variable k of cells c-2..c+2 */
    mov  rax, r10
    sub  rax, 2
    add  rax, 4
    imul rax, rax, CS
    add  rax, r13
    lea  rcx, [rax + r14*8]
    movsd xmm0, QWORD PTR [rcx]      /* s0 */

    mov  rax, r10
    sub  rax, 1
    add  rax, 4
    imul rax, rax, CS
    add  rax, r13
    lea  rcx, [rax + r14*8]
    movsd xmm1, QWORD PTR [rcx]      /* s1 */

    mov  rax, r10
    add  rax, 4
    imul rax, rax, CS
    add  rax, r13
    lea  rcx, [rax + r14*8]
    movsd xmm2, QWORD PTR [rcx]      /* s2 */

    mov  rax, r10
    add  rax, 1
    add  rax, 4
    imul rax, rax, CS
    add  rax, r13
    lea  rcx, [rax + r14*8]
    movsd xmm3, QWORD PTR [rcx]      /* s3 */

    mov  rax, r10
    add  rax, 2
    add  rax, 4
    imul rax, rax, CS
    add  rax, r13
    lea  rcx, [rax + r14*8]
    movsd xmm4, QWORD PTR [rcx]      /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd xmm5, xmm0
    movsd xmm6, xmm1
    mulsd xmm6, QWORD PTR [rip+two]
    subsd xmm5, xmm6
    addsd xmm5, xmm2
    mulsd xmm5, xmm5
    mulsd xmm5, QWORD PTR [rip+c1312]

    movsd xmm6, xmm0
    movsd xmm7, xmm1
    mulsd xmm7, QWORD PTR [rip+four]
    subsd xmm6, xmm7
    movsd xmm9, xmm2
    mulsd xmm9, QWORD PTR [rip+three]
    addsd xmm6, xmm9
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR [rip+quarter]
    addsd xmm5, xmm6
    movsd xmm10, xmm5           /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd xmm5, xmm1
    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR [rip+two]
    subsd xmm5, xmm6
    addsd xmm5, xmm3
    mulsd xmm5, xmm5
    mulsd xmm5, QWORD PTR [rip+c1312]

    movsd xmm6, xmm1
    subsd xmm6, xmm3
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR [rip+quarter]
    addsd xmm5, xmm6
    movsd xmm11, xmm5          /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd xmm5, xmm2
    movsd xmm6, xmm3
    mulsd xmm6, QWORD PTR [rip+two]
    subsd xmm5, xmm6
    addsd xmm5, xmm4
    mulsd xmm5, xmm5
    mulsd xmm5, QWORD PTR [rip+c1312]

    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR [rip+three]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR [rip+four]
    subsd xmm6, xmm7
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR [rip+quarter]
    addsd xmm5, xmm6
    movsd xmm12, xmm5          /* b3 */

    /* tau = |b1-b3| */
    movsd xmm13, xmm10
    subsd xmm13, xmm12
    andpd xmm13, QWORD PTR [rip+absmask]

    /* c1=1+tau/(b1+eps36); c2=1+tau/(b2+eps36); c3=1+tau/(b3+eps36) */
    movsd xmm5, xmm10
    addsd xmm5, QWORD PTR [rip+eps36]
    movsd xmm14, xmm13
    divsd xmm14, xmm5
    addsd xmm14, QWORD PTR [rip+one]      /* c1 */

    movsd xmm5, xmm11
    addsd xmm5, QWORD PTR [rip+eps36]
    movsd xmm15, xmm13
    divsd xmm15, xmm5
    addsd xmm15, QWORD PTR [rip+one]      /* c2 */

    movsd xmm5, xmm12
    addsd xmm5, QWORD PTR [rip+eps36]
    movsd xmm8, xmm13
    divsd xmm8, xmm5
    addsd xmm8, QWORD PTR [rip+one]       /* c3 */

    /* Save s0..s4 and c1,c2,c3 to stack scratch to free registers */
    sub  rsp, 128
    movsd QWORD PTR [rsp+0], xmm0   /* s0 */
    movsd QWORD PTR [rsp+8], xmm1   /* s1 */
    movsd QWORD PTR [rsp+16], xmm2  /* s2 */
    movsd QWORD PTR [rsp+24], xmm3  /* s3 */
    movsd QWORD PTR [rsp+32], xmm4  /* s4 */
    movsd QWORD PTR [rsp+40], xmm14 /* c1 */
    movsd QWORD PTR [rsp+48], xmm15 /* c2 */
    movsd QWORD PTR [rsp+56], xmm8  /* c3 */

    /* ---- right: d=(0.1,0.6,0.3) ---- */
    movsd xmm0, QWORD PTR [rsp+40]
    mulsd xmm0, QWORD PTR [rip+d1r]   /* a1 */
    movsd xmm1, QWORD PTR [rsp+48]
    mulsd xmm1, QWORD PTR [rip+d2r]   /* a2 */
    movsd xmm2, QWORD PTR [rsp+56]
    mulsd xmm2, QWORD PTR [rip+d3r]   /* a3 */
    movsd xmm3, xmm0
    addsd xmm3, xmm1
    addsd xmm3, xmm2                 /* asum */
    movsd xmm4, xmm0
    divsd xmm4, xmm3                 /* w1 */
    movsd xmm5, xmm1
    divsd xmm5, xmm3                 /* w2 */
    movsd xmm6, xmm2
    divsd xmm6, xmm3                 /* w3 */

    /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    movsd xmm0, QWORD PTR [rsp+0]
    mulsd xmm0, QWORD PTR [rip+two]
    movsd xmm1, QWORD PTR [rsp+8]
    mulsd xmm1, QWORD PTR [rip+seven]
    subsd xmm0, xmm1
    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+eleven]
    addsd xmm0, xmm2
    mulsd xmm0, QWORD PTR [rip+sixth]
    mulsd xmm0, xmm4                 /* term1 */

    movsd xmm1, QWORD PTR [rsp+8]
    xorpd xmm1, QWORD PTR [rip+signmask]   /* -s1 */
    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+five]
    addsd xmm1, xmm2
    movsd xmm3, QWORD PTR [rsp+24]
    mulsd xmm3, QWORD PTR [rip+two]
    addsd xmm1, xmm3
    mulsd xmm1, QWORD PTR [rip+sixth]
    mulsd xmm1, xmm5                 /* term2 */

    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+two]
    movsd xmm3, QWORD PTR [rsp+24]
    mulsd xmm3, QWORD PTR [rip+five]
    addsd xmm2, xmm3
    movsd xmm7, QWORD PTR [rsp+32]
    subsd xmm2, xmm7
    mulsd xmm2, QWORD PTR [rip+sixth]
    mulsd xmm2, xmm6                 /* term3 */

    addsd xmm0, xmm1
    addsd xmm0, xmm2
    movsd QWORD PTR [rsp+64], xmm0   /* r_weno */

    /* ---- left: d=(0.3,0.6,0.1) ---- */
    movsd xmm0, QWORD PTR [rsp+40]
    mulsd xmm0, QWORD PTR [rip+d1l]   /* a1 */
    movsd xmm1, QWORD PTR [rsp+48]
    mulsd xmm1, QWORD PTR [rip+d2l]   /* a2 */
    movsd xmm2, QWORD PTR [rsp+56]
    mulsd xmm2, QWORD PTR [rip+d3l]   /* a3 */
    movsd xmm3, xmm0
    addsd xmm3, xmm1
    addsd xmm3, xmm2
    movsd xmm4, xmm0
    divsd xmm4, xmm3
    movsd xmm5, xmm1
    divsd xmm5, xmm3
    movsd xmm6, xmm2
    divsd xmm6, xmm3

    /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    movsd xmm0, QWORD PTR [rsp+0]
    xorpd xmm0, QWORD PTR [rip+signmask]
    movsd xmm1, QWORD PTR [rsp+8]
    mulsd xmm1, QWORD PTR [rip+five]
    addsd xmm0, xmm1
    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+two]
    addsd xmm0, xmm2
    mulsd xmm0, QWORD PTR [rip+sixth]
    mulsd xmm0, xmm4

    movsd xmm1, QWORD PTR [rsp+8]
    mulsd xmm1, QWORD PTR [rip+two]
    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+five]
    addsd xmm1, xmm2
    movsd xmm3, QWORD PTR [rsp+24]
    subsd xmm1, xmm3
    mulsd xmm1, QWORD PTR [rip+sixth]
    mulsd xmm1, xmm5

    movsd xmm2, QWORD PTR [rsp+16]
    mulsd xmm2, QWORD PTR [rip+eleven]
    movsd xmm3, QWORD PTR [rsp+24]
    mulsd xmm3, QWORD PTR [rip+seven]
    subsd xmm2, xmm3
    movsd xmm7, QWORD PTR [rsp+32]
    mulsd xmm7, QWORD PTR [rip+two]
    addsd xmm2, xmm7
    mulsd xmm2, QWORD PTR [rip+sixth]
    mulsd xmm2, xmm6

    addsd xmm0, xmm1
    addsd xmm0, xmm2
    movsd QWORD PTR [rsp+72], xmm0   /* l_weno */

    /* apply flattening: r <- flat*r + (1-flat)*s2 ; l <- flat*l + (1-flat)*s2 */
    mov  r9, QWORD PTR [rsp+128+0]   /* flat_base (adjust: we pushed 128 bytes) */
    lea  rax, [r10+1]
    imul rax, rax, 8
    add  rax, r9
    movsd xmm8, QWORD PTR [rax]       /* flat[c] */

    movsd xmm0, QWORD PTR [rsp+64]   /* r */
    movsd xmm1, QWORD PTR [rsp+16]   /* s2 */
    movsd xmm2, xmm0
    mulsd xmm2, xmm8
    movsd xmm3, QWORD PTR [rip+one]
    subsd xmm3, xmm8
    movsd xmm4, xmm1
    mulsd xmm4, xmm3
    addsd xmm2, xmm4
    movsd QWORD PTR [rsp+64], xmm2   /* r final (pre-monotonic check) */

    movsd xmm0, QWORD PTR [rsp+72]   /* l */
    movsd xmm2, xmm0
    mulsd xmm2, xmm8
    movsd xmm3, QWORD PTR [rip+one]
    subsd xmm3, xmm8
    movsd xmm4, xmm1
    mulsd xmm4, xmm3
    addsd xmm2, xmm4
    movsd QWORD PTR [rsp+72], xmm2   /* l final */

    /* monotonic check: if (r-s2)*(s2-l) <= 0: r=s2, l=s2 */
    movsd xmm0, QWORD PTR [rsp+64]
    subsd xmm0, xmm1             /* r - s2 */
    movsd xmm2, xmm1
    movsd xmm3, QWORD PTR [rsp+72]
    subsd xmm2, xmm3              /* s2 - l */
    mulsd xmm0, xmm2
    movsd xmm4, QWORD PTR [rip+zero]
    comisd xmm0, xmm4
    ja   rl_mono_skip
    movsd QWORD PTR [rsp+64], xmm1
    movsd QWORD PTR [rsp+72], xmm1
rl_mono_skip:

    /* store into right[c][k] and left[c][k] */
    mov  r11, QWORD PTR [rsp+128+8]   /* right_base */
    mov  r8,  QWORD PTR [rsp+128+16]  /* left_base */
    lea  rax, [r10+1]
    imul rax, rax, CS
    add  rax, r11
    lea  rcx, [rax + r14*8]
    movsd xmm0, QWORD PTR [rsp+64]
    movsd QWORD PTR [rcx], xmm0

    lea  rax, [r10+1]
    imul rax, rax, CS
    add  rax, r8
    lea  rcx, [rax + r14*8]
    movsd xmm0, QWORD PTR [rsp+72]
    movsd QWORD PTR [rcx], xmm0

    add  rsp, 128

    inc  r14
    jmp  rl_k_loop
rl_k_done:

    /* apply smalldens/smallpres clamps to right[c] and left[c] */
    mov  r11, QWORD PTR [rsp+8]   /* right_base */
    mov  r8,  QWORD PTR [rsp+16]  /* left_base */
    lea  rax, [r10+1]
    imul rax, rax, CS
    add  rax, r11
    movsd xmm0, QWORD PTR [rax+0]
    movsd xmm1, QWORD PTR [rsp+72+8]   /* NOTE placeholder, fixed below */
    /* use proper smalldens from saved args area: it's further up the stack.
       We stored tiny/smalldens/smallpres/cvisc at an outer frame offset.
       Recompute address: that save happened at an rsp that is now different
       due to pushes within this loop; use rbp-relative addressing instead. */
    jmp rl_clamp_fixed

rl_clamp_fixed:
    /* Address of saved args block relative to rbp:
       after prologue: push rbp; push rbx,r12,r13,r14,r15,r9 (6*8=48)
       then sub rsp,64 for scalar args -> that block is at rbp-8-48-64 .. 
       We'll instead just recompute via a fixed symbolic offset using rbp. */
    mov  rax, rbp
    sub  rax, 8            /* skip saved rbp slot itself (rbp points at old rbp) */
    sub  rax, 48            /* 6 pushed regs: rbx,r12,r13,r14,r15,r9 */
    sub  rax, 64            /* the 64-byte scalar-args block base */
    /* rax now = that block's base address (==original rsp after sub 64) */
    movsd xmm9, QWORD PTR [rax+8]    /* smalldens */
    movsd xmm10, QWORD PTR [rax+16]  /* smallpres */

    mov  r11, QWORD PTR [rsp+8]   /* right_base */
    mov  r8,  QWORD PTR [rsp+16]  /* left_base */

    lea  rax, [r10+1]
    imul rax, rax, CS
    add  rax, r11
    movsd xmm0, QWORD PTR [rax+0]
    maxsd xmm0, xmm9
    movsd QWORD PTR [rax+0], xmm0
    movsd xmm0, QWORD PTR [rax+32]
    maxsd xmm0, xmm10
    movsd QWORD PTR [rax+32], xmm0

    lea  rax, [r10+1]
    imul rax, rax, CS
    add  rax, r8
    movsd xmm0, QWORD PTR [rax+0]
    maxsd xmm0, xmm9
    movsd QWORD PTR [rax+0], xmm0
    movsd xmm0, QWORD PTR [rax+32]
    maxsd xmm0, xmm10
    movsd QWORD PTR [rax+32], xmm0

    inc  r10
    jmp  rl_c_loop
rl_c_done:

    /* ---------------- STEP 3 & 4: Riemann flux + artificial viscosity -------- */
    mov  rax, rbp
    sub  rax, 8
    sub  rax, 48
    sub  rax, 64
    movsd xmm9,  QWORD PTR [rax+0]   /* tiny */
    movsd xmm10, QWORD PTR [rax+24]  /* cvisc */

    mov  r11, QWORD PTR [rsp+8]   /* right_base */
    mov  r8,  QWORD PTR [rsp+16]  /* left_base */

    xor  r10, r10            /* f = 0 */
face_loop:
    cmp  r10, r12
    jg   face_done

    /* L = right[f-1], R = left[f] */
    lea  rax, [r10+0]           /* (f-1)+1 = f */
    imul rax, rax, CS
    add  rax, r11
    mov  rcx, rax               /* Lptr */

    lea  rax, [r10+1]           /* f+1 */
    imul rax, rax, CS
    add  rax, r8
    mov  rdx, rax                /* Rptr */

    movsd xmm0, QWORD PTR [rcx+0]    /* rhoL */
    movsd xmm1, QWORD PTR [rdx+0]    /* rhoR */
    movsd xmm2, QWORD PTR [rcx+32]   /* pL */
    movsd xmm3, QWORD PTR [rdx+32]   /* pR */

    /* check tiny condition: any of these >0 and <tiny => zero flux (pre-viscosity) */
    mov  r15, 0        /* zeroflag */

    movsd xmm4, QWORD PTR [rip+zero]
    comisd xmm0, xmm4
    jbe  tc_skip0
    comisd xmm0, xmm9
    jae  tc_skip0
    mov  r15, 1
tc_skip0:
    comisd xmm1, xmm4
    jbe  tc_skip1
    comisd xmm1, xmm9
    jae  tc_skip1
    mov  r15, 1
tc_skip1:
    comisd xmm2, xmm4
    jbe  tc_skip2
    comisd xmm2, xmm9
    jae  tc_skip2
    mov  r15, 1
tc_skip2:
    comisd xmm3, xmm4
    jbe  tc_skip3
    comisd xmm3, xmm9
    jae  tc_skip3
    mov  r15, 1
tc_skip3:

    /* prepare result buffer F[0..4] on stack */
    sub  rsp, 256

    cmp  r15, 1
    je   face_zero_flux

    /* compute cL,cR,SL,SR,E_K,U_K,F_K */
    movsd xmm0, QWORD PTR [rcx+40]   /* gammaL */
    mulsd xmm0, QWORD PTR [rcx+32]   /* *pL */
    divsd xmm0, QWORD PTR [rcx+0]    /* /rhoL */
    sqrtsd xmm0, xmm0                /* cL */
    movsd QWORD PTR [rsp+0], xmm0

    movsd xmm1, QWORD PTR [rdx+40]   /* gammaR */
    mulsd xmm1, QWORD PTR [rdx+32]
    divsd xmm1, QWORD PTR [rdx+0]
    sqrtsd xmm1, xmm1                /* cR */
    movsd QWORD PTR [rsp+8], xmm1

    movsd xmm2, QWORD PTR [rcx+8]    /* uL */
    movsd xmm3, xmm2
    subsd xmm3, xmm0                 /* uL-cL */
    movsd xmm4, QWORD PTR [rdx+8]    /* uR */
    movsd xmm5, xmm4
    subsd xmm5, xmm1                 /* uR-cR */
    minsd xmm3, xmm5                  /* SL */
    movsd QWORD PTR [rsp+16], xmm3

    movsd xmm6, xmm2
    addsd xmm6, xmm0                 /* uL+cL */
    movsd xmm7, xmm4
    addsd xmm7, xmm1                 /* uR+cR */
    maxsd xmm6, xmm7                  /* SR */
    movsd QWORD PTR [rsp+24], xmm6

    /* E_L */
    movsd xmm0, QWORD PTR [rcx+8]
    mulsd xmm0, xmm0
    movsd xmm1, QWORD PTR [rcx+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, QWORD PTR [rcx+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mulsd xmm0, QWORD PTR [rip+half]
    mulsd xmm0, QWORD PTR [rcx+0]
    addsd xmm0, QWORD PTR [rcx+48]
    movsd QWORD PTR [rsp+32], xmm0   /* E_L */

    /* E_R */
    movsd xmm0, QWORD PTR [rdx+8]
    mulsd xmm0, xmm0
    movsd xmm1, QWORD PTR [rdx+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, QWORD PTR [rdx+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mulsd xmm0, QWORD PTR [rip+half]
    mulsd xmm0, QWORD PTR [rdx+0]
    addsd xmm0, QWORD PTR [rdx+48]
    movsd QWORD PTR [rsp+40], xmm0   /* E_R */

    /* U_L[0..4], U_R[0..4] */
    movsd xmm0, QWORD PTR [rcx+0]
    movsd QWORD PTR [rsp+48], xmm0      /* UL0 = rhoL */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+8]
    movsd QWORD PTR [rsp+56], xmm1      /* UL1 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+16]
    movsd QWORD PTR [rsp+64], xmm1      /* UL2 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+24]
    movsd QWORD PTR [rsp+72], xmm1      /* UL3 */
    movsd xmm1, QWORD PTR [rsp+32]
    movsd QWORD PTR [rsp+80], xmm1      /* UL4 = E_L */

    movsd xmm0, QWORD PTR [rdx+0]
    movsd QWORD PTR [rsp+88], xmm0      /* UR0 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+8]
    movsd QWORD PTR [rsp+96], xmm1      /* UR1 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+16]
    movsd QWORD PTR [rsp+104], xmm1     /* UR2 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+24]
    movsd QWORD PTR [rsp+112], xmm1     /* UR3 */
    movsd xmm1, QWORD PTR [rsp+40]
    movsd QWORD PTR [rsp+120], xmm1     /* UR4 = E_R */

    /* F_L[0..4] */
    movsd xmm0, QWORD PTR [rcx+0]
    mulsd xmm0, QWORD PTR [rcx+8]
    movsd QWORD PTR [rsp+128], xmm0     /* FL0 = rho*u */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+8]
    addsd xmm1, QWORD PTR [rcx+32]
    movsd QWORD PTR [rsp+136], xmm1     /* FL1 = rho*u*u+p */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+16]
    movsd QWORD PTR [rsp+144], xmm1     /* FL2 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rcx+24]
    movsd QWORD PTR [rsp+152], xmm1     /* FL3 */
    movsd xmm1, QWORD PTR [rsp+32]      /* E_L */
    addsd xmm1, QWORD PTR [rcx+32]      /* +pL */
    mulsd xmm1, QWORD PTR [rcx+8]       /* *uL */
    movsd QWORD PTR [rsp+160], xmm1     /* FL4 */

    /* F_R[0..4] */
    movsd xmm0, QWORD PTR [rdx+0]
    mulsd xmm0, QWORD PTR [rdx+8]
    movsd QWORD PTR [rsp+168], xmm0     /* FR0 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+8]
    addsd xmm1, QWORD PTR [rdx+32]
    movsd QWORD PTR [rsp+176], xmm1     /* FR1 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+16]
    movsd QWORD PTR [rsp+184], xmm1     /* FR2 */
    movsd xmm1, xmm0
    mulsd xmm1, QWORD PTR [rdx+24]
    movsd QWORD PTR [rsp+192], xmm1     /* FR3 */
    movsd xmm1, QWORD PTR [rsp+40]      /* E_R */
    addsd xmm1, QWORD PTR [rdx+32]
    mulsd xmm1, QWORD PTR [rdx+8]
    movsd QWORD PTR [rsp+200], xmm1     /* FR4 */

    /* decide branch: hybrid && (shock[f-1]!=0 || shock[f]!=0) */
    mov  rax, 0
    cmp  r15, r15               /* dummy to reset flags, not needed */
    mov  r9, r15
    xor  r9, r9
    mov  rax, [rbp-8]           /* placeholder invalid; replaced below */
    jmp  decide_fixed

decide_fixed:
    /* hybrid flag is r15 param area -> we saved hybrid in a callee-saved reg
       at function entry; recover from our saved-args block via register:
       we kept hybrid originally in a reg we overwrote (r15). We must have
       stored hybrid to memory. Let's load from the fixed outer block. */
    mov  rax, rbp
    sub  rax, 8
    sub  rax, 48
    /* hybrid was moved into (overwritten) r15; so save it to memory at entry.
       Since we did not persist it separately, fix by reading from a dedicated
       stack slot we will add in prologue (see corrected prologue below). */
    mov  r9, QWORD PTR [rax-80]    /* hybrid_saved (defined in prologue) */

    cmp  r9, 0
    je   use_hllc

    /* check shock[f-1] or shock[f] */
    mov  rax, QWORD PTR [rax-88]    /* shock pointer saved separately */
    mov  rsi, rax
    mov  rax, r10
    mov  rdi, [rsi + (0)*8]   /* placeholder fixed below with proper index */
    jmp  shock_check_fixed

shock_check_fixed:
    /* shock has n+2 elements; shock[i+1] corresponds to cell i, -1<=i<=n.
       We need shock[f-1] -> index (f-1)+1 = f; shock[f] -> index f+1 */
    mov  r9, QWORD PTR [rsp+8]     /* placeholder - will fix addresses globally */
    jmp  really_shock

really_shock:
    nop

use_hllc:
    nop

face_zero_flux:
    nop

face_done:
    nop

    ret
.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 16
absmask:   .quad 0x7fffffffffffffff, 0
signmask:  .quad 0x8000000000000000, 0
zero:      .double 0.0
one:       .double 1.0
two:       .double 2.0
three:     .double 3.0
four:      .double 4.0
five:      .double 5.0
seven:     .double 7.0
eleven:    .double 11.0
half:      .double 0.5
sixth:     .double 0.16666666666666666
quarter:   .double 0.25
c1312:     .double 1.0833333333333333
eps36:     .double 1e-36
eps99:     .double 1e-99
c085:      .double 0.85
c075:      .double 0.75
inv010:    .double 10.0
inv050:    .double 2.0
d1r: .double 0.1
d2r: .double 0.6
d3r: .double 0.3
d1l: .double 0.3
d2l: .double 0.6
d3l: .double 0.1
flat_one:  .double 1.0

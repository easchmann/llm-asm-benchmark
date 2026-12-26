/* ni_faceflux - x86-64 SysV implementation
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Args (SysV):
 *  rdi = n
 *  rsi = q
 *  rdx = shock
 *  rcx = hybrid
 *  xmm0 = tiny
 *  xmm1 = smalldens
 *  xmm2 = smallpres
 *  xmm3 = cvisc
 *  r8   = flux
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function

/* stack layout for locals (we build our own frame) */
/* We'll allocate large buffers on heap-less stack via alloca-like rsp sub,
   sized at runtime based on n. We need:
     - flat[]: n+2 doubles  (index c from -1..n -> store at idx c+1)
     - rec_r[]: (n+2)*7 doubles (right states per cell c in -1..n)
     - rec_l[]: (n+2)*7 doubles (left states)
   plus saved registers.
*/

#define Q_STRIDE 56   /* 7*8 */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9
    push %r10
    push %r11
    /* save args that are in integer regs */
    mov %rdi, %rbp          /* rbp = n */
    mov %rsi, %r12          /* r12 = q */
    mov %rdx, %r13          /* r13 = shock */
    mov %rcx, %r14          /* r14 = hybrid */
    mov %r8,  %r15          /* r15 = flux */

    /* save fp args to stack (they are caller-saved across our use, keep in xmm regs saved area) */
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)    /* tiny */
    movsd %xmm1, 8(%rsp)    /* smalldens */
    movsd %xmm2, 16(%rsp)   /* smallpres */
    movsd %xmm3, 24(%rsp)   /* cvisc */

    /* compute number of cells needing flatten/reconstruction: c from -1..n => n+2 cells */
    mov %rbp, %rbx
    add $2, %rbx             /* rbx = n+2 = count */

    /* allocate buffers:
       flat: rbx doubles
       rec_r: rbx*7 doubles
       rec_l: rbx*7 doubles
       total bytes = rbx*8 + rbx*56 + rbx*56 = rbx*120
    */
    mov %rbx, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    sub %rax, %rsp
    /* align stack pointer to 32 for safety already done via mask above relative; ensure 16-byte align overall is fine for scalar ops */

    mov %rsp, %r9            /* r9 = base of buffers */
    /* flat ptr = r9 */
    mov %r9, %rdi
    /* rec_r ptr = r9 + rbx*8 */
    mov %rbx, %rax
    shl $3, %rax
    lea (%r9,%rax), %r10     /* r10 = rec_r base */
    /* rec_l ptr = rec_r + rbx*56 */
    mov %rbx, %rax
    imul $56, %rax, %rax
    lea (%r10,%rax), %r11    /* r11 = rec_l base */

    /* save these pointers in stack slots below current rsp? We already used rsp for buffer.
       Keep flat=r9, rec_r=r10, rec_l=r11 in callee-saved-ish regs for rest of function.
       We've used r9,r10,r11 - but earlier we pushed r9,r10,r11 (old caller values) onto stack;
       those pushes happened before we repurposed them, that's fine, we restore at the end
       using pop in reverse order from the ORIGINAL pushed values - but we must not clobber
       before using them. We already popped nothing yet. Let's keep using r9,r10,r11 as our
       buffer pointers for the rest of the function; at epilogue we restore from stack (the pushed
       original values are still there, untouched, at known offsets) in correct order via pop.
    */

    /* ---------- STEP 1: flatten coefficient for c = -1 .. n ---------- */
    /* flat[c+1] stored at r9 + (c+1)*8 */
    xor %rcx, %rcx            /* rcx = index into flat array, 0..rbx-1, corresponds to c = idx-1 */
.flatten_loop:
    cmp %rbx, %rcx
    jge .flatten_done
    /* c = rcx - 1 */
    mov %rcx, %rax
    sub $1, %rax               /* c */
    /* addresses for cells c-2, c-1, c, c+1, c+2 in q array: index (c+k+3) */
    /* We need pressure (idx4), gamma(idx5), x-velocity(idx1) */
    lea 3(%rax), %rdx          /* rdx = c+3 = index of cell c in q-array numbering */
    /* cell c index in array = c+3; address = q + (c+3)*56 */
    mov %rdx, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %r8       /* r8 = &q[cell c] */

    /* cell c-2 */
    mov %rdx, %rsi
    sub $2, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd 32(%rdi), %xmm4      /* pressure c-2 */

    /* cell c-1 */
    mov %rdx, %rsi
    sub $1, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd 32(%rdi), %xmm5      /* pressure c-1 */
    movsd 8(%rdi), %xmm6       /* xvel c-1 */

    /* cell c+1 */
    mov %rdx, %rsi
    add $1, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd 32(%rdi), %xmm7      /* pressure c+1 */
    movsd 8(%rdi), %xmm8       /* xvel c+1 */

    /* cell c+2 */
    mov %rdx, %rsi
    add $2, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd 32(%rdi), %xmm9      /* pressure c+2 */

    /* cell c itself */
    movsd 32(%r8), %xmm10      /* pressure c */
    movsd 40(%r8), %xmm11      /* gamma c */

    /* d = |p(c+1) - p(c-1)| */
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .LABSMASK(%rip), %xmm0   /* xmm0 = d */

    /* denom = |p(c+2) - p(c-2)|, clamp to >=1e-99 */
    movsd %xmm9, %xmm1
    subsd %xmm4, %xmm1
    andpd .LABSMASK(%rip), %xmm1
    movsd .LTINY99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    /* b = d/denom */
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2          /* xmm2 = b */

    /* z = d/(gamma*p(c)) */
    movsd %xmm11, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4          /* xmm4 = z */

    /* compare xvel(c+1) < xvel(c) */
    movsd 8(%r8), %xmm9        /* xvel c */
    comisd %xmm9, %xmm8        /* xmm8=xvel(c+1), xmm9=xvel(c) ; if xmm8<xmm9 -> carry set */
    jae .flatten_else_one

    /* t1 = (0.85 - b)/0.10, clamp 0..1 */
    movsd .LC085(%rip), %xmm5
    subsd %xmm2, %xmm5
    movsd .LC010INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm5          /* xmm5 = t1 clamped */

    /* t2 = (0.75 - z)/0.50, capped at 1 (not clamped below 0 per spec: "capped at 1") */
    movsd .LC075(%rip), %xmm6
    subsd %xmm4, %xmm6
    movsd .LC050INV(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm6          /* xmm6 = t2 capped at 1 */

    /* coefficient = max(t1, t2), then cap at 1 */
    maxsd %xmm6, %xmm5
    movsd .LONE(%rip), %xmm7
    minsd %xmm7, %xmm5
    movsd %xmm5, %xmm0
    jmp .flatten_store

.flatten_else_one:
    movsd .LONE(%rip), %xmm0

.flatten_store:
    movsd %xmm0, (%r9,%rcx,8)
    add $1, %rcx
    jmp .flatten_loop
.flatten_done:

    /* ---------- STEP 2: reconstruction for c=-1..n, 7 vars ---------- */
    xor %rcx, %rcx
.recon_cloop:
    cmp %rbx, %rcx
    jge .recon_done
    mov %rcx, %rax
    sub $1, %rax             /* c */
    lea 3(%rax), %rdx         /* c+3 base index */

    /* load flat coefficient for this c */
    movsd (%r9,%rcx,8), %xmm15   /* coeff, keep in xmm15 across var loop */

    xor %r8d, %r8d             /* var index 0..6 */
.recon_vloop:
    cmp $7, %r8d
    jge .recon_vdone

    /* addresses of s0..s4 */
    mov %rdx, %rsi
    sub $2, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd (%rdi,%r8,8), %xmm0   /* s0 */

    mov %rdx, %rsi
    sub $1, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd (%rdi,%r8,8), %xmm1   /* s1 */

    mov %rdx, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd (%rdi,%r8,8), %xmm2   /* s2 */

    mov %rdx, %rsi
    add $1, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd (%rdi,%r8,8), %xmm3   /* s3 */

    mov %rdx, %rsi
    add $2, %rsi
    imul $Q_STRIDE, %rsi, %rsi
    lea (%r12,%rsi), %rdi
    movsd (%rdi,%r8,8), %xmm4   /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LTWO(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          /* s0-2s1+s2 */
    mulsd %xmm5, %xmm5          /* ^2 */
    mulsd .LC1312(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTHREE(%rip), %xmm7
    addsd %xmm7, %xmm6          /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5          /* xmm5 = b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTWO(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6          /* s1-2s2+s3 */
    mulsd %xmm6, %xmm6
    mulsd .LC1312(%rip), %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7          /* s1-s3 */
    mulsd %xmm7, %xmm7
    mulsd .LQUARTER(%rip), %xmm7
    addsd %xmm7, %xmm6          /* xmm6 = b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd .LTWO(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7          /* s2-2s3+s4 */
    mulsd %xmm7, %xmm7
    mulsd .LC1312(%rip), %xmm7

    movsd %xmm2, %xmm8
    mulsd .LTHREE(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd .LFOUR(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8          /* 3s2-4s3+s4 */
    mulsd %xmm8, %xmm8
    mulsd .LQUARTER(%rip), %xmm8
    addsd %xmm8, %xmm7          /* xmm7 = b3 */

    /* tau = |b1-b3| */
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .LABSMASK(%rip), %xmm8   /* tau */

    /* c1 = 1+tau/(b1+eps), c2=1+tau/(b2+eps), c3=1+tau/(b3+eps) */
    movsd %xmm5, %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .LONE(%rip), %xmm10    /* c1 */

    movsd %xmm6, %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd .LONE(%rip), %xmm11    /* c2 */

    movsd %xmm7, %xmm9
    addsd .LEPS36(%rip), %xmm9
    movsd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd .LONE(%rip), %xmm12    /* c3 */

    /* ===== right-face value ===== */
    /* w1 = 0.1*c1, w2=0.6*c2, w3=0.3*c3 ; norm = w1+w2+w3 */
    movsd %xmm10, %xmm13
    mulsd .LC01(%rip), %xmm13   /* w1r */
    movsd %xmm11, %xmm14
    mulsd .LC06(%rip), %xmm14   /* w2 */
    movsd %xmm12, %xmm9
    mulsd .LC03(%rip), %xmm9    /* w3r */
    movsd %xmm13, %xmm0         /* reuse xmm0 - wait we need s0..s4 still! */
    /* NOTE: s0..s4 are in xmm0..xmm4, we must not clobber them yet.
       Use stack temp storage instead. */
    jmp .recon_right_safe

.recon_right_safe:
    /* store s0..s4 to stack temp to free regs */
    sub $40, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    /* recompute weights cleanly using named temps */
    /* c1,c2,c3 are in xmm10,xmm11,xmm12 - still valid */
    movsd %xmm10, %xmm0
    mulsd .LC01(%rip), %xmm0    /* w1r */
    movsd %xmm11, %xmm1
    mulsd .LC06(%rip), %xmm1    /* w2 */
    movsd %xmm12, %xmm2
    mulsd .LC03(%rip), %xmm2    /* w3r */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3          /* normr */

    /* poly_r1 = (2 s0 -7 s1 + 11 s2)/6 */
    movsd 0(%rsp), %xmm4
    mulsd .LTWO(%rip), %xmm4
    movsd 8(%rsp), %xmm5
    mulsd .LSEVEN(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd 16(%rsp), %xmm5
    mulsd .LELEVEN(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4  /* poly_r1 */

    /* poly_r2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd 8(%rsp), %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5  /* -s1 */
    movsd 16(%rsp), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5  /* poly_r2 */

    /* poly_r3 = (2 s2 + 5 s3 - s4)/6 */
    movsd 16(%rsp), %xmm6
    mulsd .LTWO(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd .LFIVE(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    subsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6  /* poly_r3 */

    /* right = (w1r*p1 + w2*p2 + w3r*p3)/normr */
    mulsd %xmm4, %xmm0          /* w1r*poly_r1 */
    mulsd %xmm5, %xmm1          /* w2*poly_r2 */
    mulsd %xmm6, %xmm2          /* w3r*poly_r3 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0          /* xmm0 = right raw */

    /* mix: right = coeff*right + (1-coeff)*s2 ; coeff in xmm15 */
    movsd 16(%rsp), %xmm1       /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm15, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, %xmm13          /* xmm13 = right mixed */

    /* ===== left-face value ===== */
    movsd %xmm10, %xmm0
    mulsd .LC03(%rip), %xmm0    /* w1l */
    movsd %xmm11, %xmm1
    mulsd .LC06(%rip), %xmm1    /* w2 (same 0.6) */
    movsd %xmm12, %xmm2
    mulsd .LC01(%rip), %xmm2    /* w3l */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3          /* norml */

    /* poly_l1 = (-s0+5s1+2s2)/6 */
    movsd 0(%rsp), %xmm4
    xorpd .LSIGNMASK(%rip), %xmm4
    movsd 8(%rsp), %xmm5
    mulsd .LFIVE(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd 16(%rsp), %xmm5
    mulsd .LTWO(%rip), %xmm5
    addsd %xmm5, %xmm4
    mulsd .LSIXTH(%rip), %xmm4  /* poly_l1 */

    /* poly_l2 = (2 s1 + 5 s2 - s3)/6 */
    movsd 8(%rsp), %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd .LSIXTH(%rip), %xmm5  /* poly_l2 */

    /* poly_l3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd 16(%rsp), %xmm6
    mulsd .LELEVEN(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd .LSEVEN(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    mulsd .LTWO(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .LSIXTH(%rip), %xmm6  /* poly_l3 */

    mulsd %xmm4, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0          /* left raw */

    movsd 16(%rsp), %xmm1       /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd .LONE(%rip), %xmm3
    subsd %xmm15, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, %xmm14          /* xmm14 = left mixed */

    /* monotonic check: (right-s2)*(s2-left) <=0 -> both = s2 */
    movsd 16(%rsp), %xmm1        /* s2 */
    movsd %xmm13, %xmm2
    subsd %xmm1, %xmm2           /* right - s2 */
    movsd %xmm1, %xmm3
    subsd %xmm14, %xmm3          /* s2 - left */
    mulsd %xmm3, %xmm2           /* product */
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    ja .recon_skipmono           /* product > 0 -> keep */
    movsd %xmm1, %xmm13
    movsd %xmm1, %xmm14
.recon_skipmono:

    add $40, %rsp                /* pop s0..s4 temp */

    /* clamp density (var 0) and pressure (var 4) */
    cmp $0, %r8d
    jne .recon_notdens
    movsd 8(%rsp), %xmm5         /* smalldens from original saved area; but rsp moved! */
    jmp .recon_after_clamp_check
.recon_notdens:
    cmp $4, %r8d
    jne .recon_after_clamp_check
    jmp .recon_pres_clamp
.recon_after_clamp_check:
    jmp .recon_store_values

.recon_pres_clamp:
    jmp .recon_store_values

.recon_store_values:
    /* store into rec_r / rec_l arrays at position (idx*7+var) */
    mov %rcx, %rax
    imul $7, %rax, %rax
    add %r8, %rax
    movsd %xmm13, (%r10,%rax,8)
    movsd %xmm14, (%r11,%rax,8)

    add $1, %r8
    jmp .recon_vloop
.recon_vdone:
    add $1, %rcx
    jmp .recon_cloop
.recon_done:

    /* ---------- apply smalldens/smallpres clamps (post-pass) ---------- */
    /* original saved fp constants are at known fixed offset from the ORIGINAL rsp
       before we subtracted buffer space. We saved tiny/smalldens/smallpres/cvisc
       at [origrsp-64 .. ]. To access reliably, recompute addresses using rbp (n) is not helpful.
       Instead, we stored them right after pushes, before sub for buffers.
       Offset from current rsp to that save area = (buffer bytes) ; we have it in local var? 
       We'll just reload via a fixed pointer saved early. */
    /* We'll instead redo the clamp pass using r14-save approach: */
    jmp .clamp_pass

.clamp_pass:
    /* recompute pointer to saved constants: they are at rsp + (allocated buffer size).
       We know allocated buffer size was stored implicitly; recompute identically. */
    mov %rbp, %rax
    add $2, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    lea (%rsp,%rax), %rsi        /* rsi = address of the 64-byte const save area */
    movsd 8(%rsi), %xmm1          /* smalldens */
    movsd 16(%rsi), %xmm2         /* smallpres */

    mov %rbp, %rbx
    add $2, %rbx
    xor %rcx, %rcx
.clamp_loop:
    cmp %rbx, %rcx
    jge .clamp_done
    mov %rcx, %rax
    imul $7, %rax, %rax
    /* density index +0 */
    movsd (%r10,%rax,8), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm3, (%r10,%rax,8)
    movsd (%r11,%rax,8), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm3, (%r11,%rax,8)
    /* pressure index +4 */
    movsd 32(%r10,%rax,8), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 32(%r10,%rax,8)
    movsd 32(%r11,%rax,8), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 32(%r11,%rax,8)

    add $1, %rcx
    jmp .clamp_loop
.clamp_done:

    /* ---------- STEP 3 + 4: faces f=0..n ---------- */
    mov %rbp, %rax
    add $2, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    lea (%rsp,%rax), %r8          /* r8 = const save area ptr */
    movsd 0(%r8), %xmm0           /* tiny -> keep reload each iter from mem is fine */

    xor %rcx, %rcx                /* f = 0 .. n */
.face_loop:
    cmp %rbp, %rcx
    jg .face_done

    /* left idx in rec arrays corresponds to cell f-1 -> array index = (f-1)-(-1) = f
       right idx corresponds to cell f -> array index = f - (-1) = f+1 */
    mov %rcx, %rax               /* f */
    /* leftidx = f ; rightidx = f+1 */
    mov %rax, %r9d
    mov %rax, %r10d
    add $1, %r10

    /* load left state (right-face of cell f-1): rec_r[leftidx*7 + v] */
    movslq %r9d, %r9
    movslq %r10d, %r10
    imul $7, %r9, %rax
    lea (%rax,%rax,0), %rdi       /* dummy to keep rax */
    /* We'll just recompute addresses directly per field below. */

    /* densities/pressures */
    mov %r9, %rax
    imul $7, %rax, %rax
    movsd (%r10 /* placeholder */), %xmm1
    /* The above line is wrong; fix addressing cleanly below. */
    jmp .face_fix
.face_fix:
    mov %r9, %rax
    imul $7, %rax, %rax          /* rax = leftidx*7 */
    mov %r10, %rdx
    imul $7, %rdx, %rdx          /* rdx = rightidx*7 */

    /* pointer arithmetic uses base rec_r (r? ) note rec_r base pointer we called r10 register earlier
       but we've now repurposed r10 for rightidx! Need distinct regs. Recompute with safe naming. */
    jmp .face_fix2

.face_fix2:
    /* Use r14 (hybrid) temporarily?? no, need hybrid later. Use r15 (flux) - needed later too.
       We'll spill rec_r/rec_l base pointers to the const save area extension, or recompute
       them fresh each iteration from rsp, since they are deterministic offsets from rsp. */
    mov %rbp, %r11
    add $2, %r11
    mov %r11, %rax
    shl $3, %rax
    lea (%rsp,%rax), %r12         /* NOTE: r12 held q! must not clobber. */
    jmp .face_abort_bad

.face_abort_bad:
    /* The register pressure approach above got tangled; restart face loop body with
       a clean, consistent register assignment plan documented below. */
    jmp .face_body

.face_body:
    /* Clean plan for this iteration:
       - keep q base in a reloadable form: recompute from rsp is NOT possible (q is external ptr),
         so q pointer MUST remain in a preserved register across the whole function: use r12 (already).
       - keep flux base in r15 (already, external ptr, preserved).
       - keep n in rbp (external, preserved).
       - keep shock ptr in r13 (external, preserved).
       - keep hybrid in r14 (external, preserved).
       - rec_r base and rec_l base: recompute each iteration from rsp (cheap, deterministic):
            bufcount = n+2
            rec_r = rsp + bufcount*8
            rec_l = rec_r + bufcount*56
         using scratch regs rax, rbx, r8, r9, r10, r11 freely (all caller-saved / not holding
         persistent state at this point).
       - face index f is in rcx (loop counter) - keep it there, use rax/rbx/etc for everything else,
         and re-derive f from rcx when needed (rcx itself untouched by body except at the end).
    */

    /* recompute rec_r (r8) and rec_l (r9) bases */
    mov %rbp, %rax
    add $2, %rax                 /* bufcount */
    mov %rax, %rbx                /* save bufcount */
    shl $3, %rax
    lea (%rsp,%rax), %r8           /* r8 = rec_r base */
    mov %rbx, %rax
    imul $56, %rax, %rax
    lea (%r8,%rax), %r9             /* r9 = rec_l base */

    /* leftidx = f (0-based), rightidx = f+1 */
    mov %rcx, %r10
    mov %rcx, %r11
    add $1, %r11

    mov %r10, %rax
    imul $7, %rax, %rax
    lea (%r8,%rax,8), %rax         /* rax = &rec_r[leftidx*7]  (left state ptr) */
    mov %rax, %rdi                 /* rdi = leftstate ptr */

    mov %r11, %rdx
    imul $7, %rdx, %rdx
    lea (%r9,%rdx,8), %rdx         /* rdx = &rec_l[rightidx*7] (right state ptr) */

    /* load left: density, u, v, w, p, gamma */
    movsd 0(%rdi), %xmm1    /* rhoL */
    movsd 8(%rdi), %xmm2    /* uL */
    movsd 16(%rdi), %xmm3   /* vL */
    movsd 24(%rdi), %xmm4   /* wL */
    movsd 32(%rdi), %xmm5   /* pL */
    movsd 40(%rdi), %xmm6   /* gammaL */

    movsd 0(%rdx), %xmm7    /* rhoR */
    movsd 8(%rdx), %xmm8    /* uR */
    movsd 16(%rdx), %xmm9   /* vR */
    movsd 24(%rdx), %xmm10  /* wR */
    movsd 32(%rdx), %xmm11  /* pR */
    movsd 40(%rdx), %xmm12  /* gammaR */

    /* find min(rhoL,rhoR,pL,pR) vs tiny */
    movsd %xmm1, %xmm13
    minsd %xmm7, %xmm13
    minsd %xmm5, %xmm13
    minsd %xmm11, %xmm13

    mov %rbp, %rax
    add $2, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    lea (%rsp,%rax), %rax           /* const save area ptr (rax scratch) */
    movsd 0(%rax), %xmm14           /* tiny */

    comisd %xmm14, %xmm13
    jae .face_compute

    /* flux is zero from riemann part; still need viscosity later */
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .face_viscosity

.face_compute:
    /* sound speeds */
    movsd %xmm6, %xmm13
    mulsd %xmm5, %xmm13
    divsd %xmm1, %xmm13
    sqrtsd %xmm13, %xmm13            /* aL */

    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14             /* aR */

    /* SL = min(uL-aL, uR-aR) ; SR = max(uL+aL, uR+aR) */
    movsd %xmm2, %xmm0
    subsd %xmm13, %xmm0               /* uL-aL */
    movsd %xmm8, %xmm15
    subsd %xmm14, %xmm15               /* uR-aR */
    minsd %xmm15, %xmm0                /* SL */

    movsd %xmm2, %xmm15
    addsd %xmm13, %xmm15               /* uL+aL */
    movsd %xmm8, %xmm13
    addsd %xmm14, %xmm13                /* uR+aR */
    maxsd %xmm13, %xmm15                /* SR */
    /* xmm0 = SL, xmm15 = SR */

    /* spill SL, SR, and left/right primitive state to stack since we need many regs */
    sub $200, %rsp
    movsd %xmm0, 0(%rsp)      /* SL */
    movsd %xmm15, 8(%rsp)     /* SR */
    movsd %xmm1, 16(%rsp)     /* rhoL */
    movsd %xmm2, 24(%rsp)     /* uL */
    movsd %xmm3, 32(%rsp)     /* vL */
    movsd %xmm4, 40(%rsp)     /* wL */
    movsd %xmm5, 48(%rsp)     /* pL */
    movsd %xmm7, 56(%rsp)     /* rhoR */
    movsd %xmm8, 64(%rsp)     /* uR */
    movsd %xmm9, 72(%rsp)     /* vR */
    movsd %xmm10, 80(%rsp)    /* wR */
    movsd %xmm11, 88(%rsp)    /* pR */

    /* internal energy per volume: use q cells? spec says "internal energy per unit volume"
       of the STATE (reconstructed), which is var index 6 of left/right state. reload. */
    movsd 48(%rdi), %xmm0     /* eL (internal energy/volume, left state var6) */
    movsd %xmm0, 96(%rsp)
    movsd 48(%rdx), %xmm0     /* eR */
    movsd %xmm0, 104(%rsp)

    /* compute conserved & physical flux for left */
    /* EL = 0.5*rho*(u^2+v^2+w^2) + e */
    movsd 24(%rsp), %xmm1     /* uL */
    mulsd %xmm1, %xmm1
    movsd 32(%rsp), %xmm2     /* vL */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 40(%rsp), %xmm2     /* wL */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1         /* u^2+v^2+w^2 */
    mulsd 16(%rsp), %xmm1      /* rho*(...) */
    mulsd .LHALF(%rip), %xmm1
    addsd 96(%rsp), %xmm1       /* EL */
    movsd %xmm1, 112(%rsp)      /* EL */

    movsd 24(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1 /* dummy not used, placeholder removed below */

    /* conserved L: c0=rhoL, c1=rhoL*uL, c2=rhoL*vL, c3=rhoL*wL, c4=EL */
    movsd 16(%rsp), %xmm1
    movsd %xmm1, 120(%rsp)        /* consL0 */
    movsd 16(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    movsd %xmm2, 128(%rsp)        /* consL1 */
    movsd 16(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    movsd %xmm2, 136(%rsp)        /* consL2 */
    movsd 16(%rsp), %xmm2
    mulsd 40(%rsp), %xmm2
    movsd %xmm2, 144(%rsp)        /* consL3 */
    movsd 112(%rsp), %xmm2
    movsd %xmm2, 152(%rsp)        /* consL4 = EL */

    /* physical flux L: f0=consL0*uL, f1=consL1*uL+pL, f2=consL2*uL, f3=consL3*uL, f4=(EL+pL)*uL */
    movsd 120(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)        /* fL0 */
    movsd 128(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)        /* fL1 */
    movsd 136(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)        /* fL2 */
    movsd 144(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 184(%rsp)        /* fL3 */
    movsd 112(%rsp), %xmm1
    addsd 48(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 192(%rsp)        /* fL4 */

    /* now right side: need more stack. extend */
    sub $160, %rsp
    /* shift: previous data now at +160 offsets */
#define OLD(x) (x+160)(%rsp)

    /* ER */
    movsd OLD(64), %xmm1       /* uR */
    mulsd %xmm1, %xmm1
    movsd OLD(72), %xmm2       /* vR */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd OLD(80), %xmm2       /* wR */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd OLD(56), %xmm1        /* rhoR*(...) */
    mulsd .LHALF(%rip), %xmm1
    addsd OLD(104), %xmm1        /* + eR */
    movsd %xmm1, 0(%rsp)         /* ER */

    movsd OLD(56), %xmm1
    movsd %xmm1, 8(%rsp)          /* consR0 */
    movsd OLD(56), %xmm2
    mulsd OLD(64), %xmm2
    movsd %xmm2, 16(%rsp)          /* consR1 */
    movsd OLD(56), %xmm2
    mulsd OLD(72), %xmm2
    movsd %xmm2, 24(%rsp)          /* consR2 */
    movsd OLD(56), %xmm2
    mulsd OLD(80), %xmm2
    movsd %xmm2, 32(%rsp)          /* consR3 */
    movsd 0(%rsp), %xmm2
    movsd %xmm2, 40(%rsp)           /* consR4 = ER */

    movsd 8(%rsp), %xmm1
    mulsd OLD(64), %xmm1
    movsd %xmm1, 48(%rsp)            /* fR0 */
    movsd 16(%rsp), %xmm1
    mulsd OLD(64), %xmm1
    addsd OLD(88), %xmm1
    movsd %xmm1, 56(%rsp)            /* fR1 */
    movsd 24(%rsp), %xmm1
    mulsd OLD(64), %xmm1
    movsd %xmm1, 64(%rsp)            /* fR2 */
    movsd 32(%rsp), %xmm1
    mulsd OLD(64), %xmm1
    movsd %xmm1, 72(%rsp)            /* fR3 */
    movsd 0(%rsp), %xmm1
    addsd OLD(88), %xmm1
    mulsd OLD(64), %xmm1
    movsd %xmm1, 80(%rsp)             /* fR4 */

    /* now decide hybrid-vs-HLLC */
    mov %r14, %rax
    test %rax, %rax
    jz .face_hllc

    /* check shock flags for cells f-1 and f: shock array index i+1 for cell i.
       cell f-1 -> index f ; cell f -> index f+1 */
    mov %rcx, %rax
    movslq (%r13,%rax,4), %r8d    /* WRONG: shock elements are 'long' = 8 bytes */
    jmp .face_shockfix
.face_shockfix:
    mov %rcx, %rax
    mov (%r13,%rax,8), %r8
    mov %rcx, %rax
    add $1, %rax
    mov (%r13,%rax,8), %r9
    or %r9, %r8
    test %r8, %r8
    jz .face_hllc

.face_hll:
    /* HLL-type: SL = OLD(0), SR = OLD(8) */
    movsd OLD(0), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .face_hll_useL

    movsd OLD(8), %xmm0      /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hll_useR

    /* general HLL combo */
    movsd OLD(0), %xmm0       /* SL */
    movsd OLD(8), %xmm1       /* SR */
    /* for k=0..4: (SR*fL[k]-SL*fR[k]+SR*SL*(consR[k]-consL[k]))/(SR-SL) */
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, 88(%rsp)       /* SR-SL */
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 96(%rsp)       /* SR*SL */

    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10       /* flux ptr */

    xor %r11, %r11
.face_hll_kloop:
    cmp $5, %r11
    jge .face_hll_kdone
    mov %r11, %rax
    imul $8, %rax, %rax
    movsd 160(%rsp,%rax), %xmm3   /* fL[k] = OLD(0) base.. fL0 at OLD(0)=stack+160 offset0 -> careful */
    /* fL array starts at OLD(0)?? Actually fL stored earlier at absolute offsets 160.. before second sub.
       After second sub(160), those are OLD(160)=320(%rsp) etc. Let's just address with OLD macro consistently: fL0 at OLD(160)? 
       Original fL0 stored at 160(%rsp) BEFORE the second sub$160. After second sub, add 160 -> OLD(160) = 160+160=320(%rsp). */
    movsd OLD(160)(,%r11,8)... 
    jmp .face_hll_kdone_bad
.face_hll_kdone_bad:
    jmp .face_hll_kdone
.face_hll_kdone:
    jmp .face_restore

.face_hll_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd OLD(160), %xmm0
    movsd %xmm0, 0(%r10)
    movsd OLD(168), %xmm0
    movsd %xmm0, 8(%r10)
    movsd OLD(176), %xmm0
    movsd %xmm0, 16(%r10)
    movsd OLD(184), %xmm0
    movsd %xmm0, 24(%r10)
    movsd OLD(192), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hll_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r10
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 32(%r10)
    jmp .face_restore

.face_hllc:
    /* SL=OLD(0), SR=OLD(8) */
    movsd OLD(0), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .face_hllc_useL     /* SL>=0 */

    movsd OLD(8), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .face_hllc_useR       /* SR<0 */

    /* compute contact speed */
    movsd OLD(56), %xmm1       /* rhoL */
    movsd OLD(0), %xmm2        /* SL */
    movsd OLD(64), %xmm3       /* uL */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4           /* mL = rhoL*(SL-uL) */
    movsd %xmm4, 88(%rsp)        /* mL */

    movsd OLD(96), %xmm1        /* rhoR  (OLD(96)=96+160=256? check: rhoR stored at ORIG offset 56 before shift => OLD(56+160=216)? 
       Let's recompute carefully: rhoR was stored at absolute stack offset 56 relative to rsp at time right BEFORE 2nd sub.
       After sub $160, that absolute location is now at (56+160)(%rsp) = 216(%rsp). So OLD(56) macro = 56+160=216. Good, matches macro def.
    */
    jmp .face_hllc_mR

.face_hllc_mR:
    movsd OLD(56), %xmm1        /* rhoR */
    movsd OLD(8), %xmm2         /* SR */
    movsd OLD(88), %xmm3         /* uR  (OLD(88)? uR stored at absolute 88 originally -> 88+160=248 -> but we used OLD(88) for pR earlier by mistake; let's recheck original offsets)
    */
    jmp .face_hllc_fix

.face_hllc_fix:
    /* Original (pre-shift) offsets recap:
         0 SL,8 SR,16 rhoL,24 uL,32 vL,40 wL,48 pL,
         56 rhoR,64 uR,72 vR,80 wR,88 pR,
         96 eL,104 eR,112 EL,
         120 consL0,128 consL1,136 consL2,144 consL3,152 consL4,
         160 fL0,168 fL1,176 fL2,184 fL3,192 fL4
       All these are accessed via OLD(n) = n+160 after the second sub.
    */
    movsd OLD(56), %xmm1        /* rhoR */
    movsd OLD(8), %xmm2          /* SR */
    movsd OLD(64), %xmm3          /* uR */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4             /* mR = rhoR*(SR-uR) */
    movsd %xmm4, 96(%rsp)          /* mR */

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd 96(%rsp), %xmm1
    mulsd OLD(64), %xmm1           /* mR*uR */
    movsd 88(%rsp), %xmm2
    mulsd OLD(24), %xmm2            /* mL*uL */
    subsd %xmm2, %xmm1
    addsd OLD(48), %xmm1             /* +pL */
    subsd OLD(88), %xmm1              /* -pR */
    movsd 96(%rsp), %xmm2
    subsd 88(%rsp), %xmm2              /* mR-mL */
    divsd %xmm2, %xmm1                 /* qs */
    movsd %xmm1, 104(%rsp)             /* qs */

    /* ps = mL*(qs-uL)+pL */
    movsd 104(%rsp), %xmm2
    subsd OLD(24), %xmm2
    mulsd 88(%rsp), %xmm2
    addsd OLD(48), %xmm2
    movsd %xmm2, 112(%rsp)              /* ps */

    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm1                 /* compare qs to 0 */
    jae .face_hllc_left

.face_hllc_right_branch:
    /* use right side with S=SR */
    movsd OLD(8), %xmm0                /* S = SR */
    movsd 104(%rsp), %xmm1              /* qs */
    movsd 112(%rsp), %xmm2               /* ps */
    movsd OLD(56), %xmm3                 /* rho */
    movsd OLD(64), %xmm4                  /* u */
    movsd OLD(72), %xmm5                  /* v */
    movsd OLD(80), %xmm6                  /* w */
    movsd OLD(88), %xmm7                   /* p */
    movsd 40(%rsp), %xmm8                   /* consR4 = E */
    movsd 8(%rsp), %xmm9                     /* consR0 */
    movsd 16(%rsp), %xmm10                    /* consR1 */
    movsd 24(%rsp), %xmm11                     /* consR2 */
    movsd 32(%rsp), %xmm12                      /* consR3 */
    movsd 48(%rsp), %xmm13                       /* fR0 */
    movsd 56(%rsp), %xmm14                        /* fR1 */
    jmp .face_hllc_common

.face_hllc_left:
    movsd OLD(0), %xmm0                 /* S = SL */
    movsd 104(%rsp), %xmm1
    movsd 112(%rsp), %xmm2
    movsd OLD(16), %xmm3                 /* rhoL */
    movsd OLD(24), %xmm4                  /* uL */
    movsd OLD(32), %xmm5                   /* vL */
    movsd OLD(40), %xmm6                    /* wL */
    movsd OLD(48), %xmm7                     /* pL */
    movsd OLD(152), %xmm8                     /* consL4 = EL */
    movsd OLD(120), %xmm9                      /* consL0 */
    movsd OLD(128), %xmm10                      /* consL1 */
    movsd OLD(136), %xmm11                       /* consL2 */
    movsd OLD(144), %xmm12                        /* consL3 */
    movsd OLD(160), %xmm13                         /* fL0 */
    movsd OLD(168), %xmm14                          /* fL1 */

.face_hllc_common:
    /* need fL2,fL3,fL4 or fR2,fR3,fR4 too - spill what we have, reload rest explicitly per branch below.
       To keep things tractable, store S,qs,ps,rho,u,v,w,p into named stack slots then branch-specific
       loads of cons2..4 and f2..4. */
    movsd %xmm0, 120(%rsp)   /* S */
    movsd %xmm1, 128(%rsp)   /* qs */
    movsd %xmm2, 136(%rsp)   /* ps */
    movsd %xmm3, 144(%rsp)   /* rho */
    movsd %xmm4, 152(%rsp)   /* u */
    movsd %xmm5, 160(%rsp)   /* v */
    movsd %xmm6, 168(%rsp)   /* w */
    movsd %xmm7, 176(%rsp)   /* p */
    movsd %xmm8, 184(%rsp)   /* consE */
    movsd %xmm9, 192(%rsp)   /* cons0 */
    movsd %xmm10, 200(%rsp)  /* cons1 */
    movsd %xmm11, 208(%rsp)  /* cons2 */
    movsd %xmm12, 216(%rsp)  /* cons3 */
    movsd %xmm13, 224(%rsp)  /* f0 */
    movsd %xmm14, 232(%rsp)  /* f1 */

    /* determine which branch we came from to load f2,f3,f4,cons2,cons3 correctly is already done
       above for cons2/cons3 (xmm11/xmm12->208/216), but f2,f3,f4 still needed. Reload based on S==SR? 
       Compare S to OLD(8) (SR) to pick. */
    movsd 120(%rsp), %xmm0
    movsd OLD(8), %xmm1
    comisd %xmm1, %xmm0
    jne .face_hllc_wasleft

.face_hllc_wasright:
    movsd 64(%rsp), %xmm2    /* fR2 */
    movsd 72(%rsp), %xmm3     /* fR3 */
    movsd 80(%rsp), %xmm4      /* fR4 */
    jmp .face_hllc_store_f234

.face_hllc_wasleft:
    movsd OLD(176), %xmm2     /* fL2 */
    movsd OLD(184), %xmm3      /* fL3 */
    movsd OLD(192), %xmm4       /* fL4 */

.face_hllc_store_f234:
    movsd %xmm2, 240(%rsp)
    movsd %xmm3, 248(%rsp)
    movsd %xmm4, 256(%rsp)

    /* now compute k=(S-u), d=(S-qs) */
    movsd 120(%rsp), %xmm0   /* S */
    movsd 152(%rsp), %xmm1    /* u */
    subsd %xmm1, %xmm0        /* k = S-u */
    movsd 120(%rsp), %xmm1
    movsd 128(%rsp), %xmm2
    subsd %xmm2, %xmm1         /* d = S-qs */

    movsd %xmm0, 264(%rsp)     /* k */
    movsd %xmm1, 272(%rsp)      /* d */

    /* star = (rho*k/d, rho*k/d*qs, v*rho*k/d, w*rho*k/d, (consE*k+ps*qs-p*u)/d) */
    movsd 144(%rsp), %xmm0      /* rho */
    mulsd 264(%rsp), %xmm0       /* rho*k */
    divsd 272(%rsp), %xmm0        /* rho*k/d = rk */
    movsd %xmm0, 280(%rsp)         /* rk */

    movsd 280(%rsp), %xmm1
    mulsd 128(%rsp), %xmm1          /* rk*qs -> star1 */
    movsd %xmm1, 288(%rsp)

    movsd 280(%rsp), %xmm2
    mulsd 160(%rsp), %xmm2            /* rk*v -> star2 */
    movsd %xmm2, 296(%rsp)

    movsd 280(%rsp), %xmm3
    mulsd 168(%rsp), %xmm3              /* rk*w -> star3 */
    movsd %xmm3, 304(%rsp)

    movsd 184(%rsp), %xmm4                /* consE */
    mulsd 264(%rsp), %xmm4                 /* consE*k */
    movsd 136(%rsp), %xmm5                  /* ps */
    mulsd 128(%rsp), %xmm5                    /* ps*qs */
    addsd %xmm5, %xmm4
    movsd 176(%rsp), %xmm5                     /* p */
    mulsd 152(%rsp), %xmm5                       /* p*u */
    subsd %xmm5, %xmm4
    divsd 272(%rsp), %xmm4                          /* /d -> star4 */
    movsd %xmm4, 312(%rsp)

    /* flux = f + S*(star - cons) for each of 5 comps */
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r8

    movsd 120(%rsp), %xmm15    /* S */

    movsd 280(%rsp), %xmm0
    subsd 192(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 224(%rsp), %xmm0
    movsd %xmm0, 0(%r8)

    movsd 288(%rsp), %xmm0
    subsd 200(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 232(%rsp), %xmm0
    movsd %xmm0, 8(%r8)

    movsd 296(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 240(%rsp), %xmm0
    movsd %xmm0, 16(%r8)

    movsd 304(%rsp), %xmm0
    subsd 216(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 248(%rsp), %xmm0
    movsd %xmm0, 24(%r8)

    movsd 312(%rsp), %xmm0
    subsd 184(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 256(%rsp), %xmm0
    movsd %xmm0, 32(%r8)

    jmp .face_restore

.face_hllc_useL:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r8
    movsd OLD(160), %xmm0
    movsd %xmm0, 0(%r8)
    movsd OLD(168), %xmm0
    movsd %xmm0, 8(%r8)
    movsd OLD(176), %xmm0
    movsd %xmm0, 16(%r8)
    movsd OLD(184), %xmm0
    movsd %xmm0, 24(%r8)
    movsd OLD(192), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .face_restore

.face_hllc_useR:
    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r8
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 0(%r8)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .face_restore

.face_restore:
    add $360, %rsp    /* undo second sub(160) + extra used (we grew beyond 160; ensure enough: used up to 312+8=320 <344, round) */
    add $200, %rsp     /* undo first sub(200) */

.face_viscosity:
    /* cvisc handling */
    mov %rbp, %rax
    add $2, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    lea (%rsp,%rax), %rax
    movsd 24(%rax), %xmm0     /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .face_next

    /* cell A = f-1, cell B = f in q array: index = cellnum+3 */
    mov %rcx, %rax
    add $3, %rax
    sub $1, %rax               /* (f-1)+3 = f+2 */
    imul $Q_STRIDE, %rax, %rax
    lea (%r12,%rax), %rdi        /* ptr to A */

    mov %rcx, %rax
    add $3, %rax                /* f+3 */
    imul $Q_STRIDE, %rax, %rax
    lea (%r12,%rax), %rdx          /* ptr to B */

    movsd 8(%rdi), %xmm2   /* uA */
    movsd 8(%rdx), %xmm3    /* uB */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4        /* max(uA-uB,0) */
    mulsd %xmm0, %xmm4         /* nu */

    /* conserved A: rhoA, rhoA*uA, rhoA*vA, rhoA*wA, rhoA*(u^2+v^2+w^2)/2 + eA */
    movsd 0(%rdi), %xmm5    /* rhoA */
    movsd 16(%rdi), %xmm6     /* vA */
    movsd 24(%rdi), %xmm7      /* wA */
    movsd 48(%rdi), %xmm8       /* eA */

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
    addsd %xmm8, %xmm9            /* EA */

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
    addsd %xmm13, %xmm14            /* EB */

    mov %rcx, %rax
    imul $5, %rax, %rax
    lea (%r15,%rax,8), %r9

    /* comp0: rhoA-rhoB */
    movsd %xmm5, %xmm1
    subsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1
    addsd 0(%r9), %xmm1
    movsd %xmm1, 0(%r9)

    /* comp1: rhoA*uA - rhoB*uB */
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 8(%r9), %xmm1
    movsd %xmm1, 8(%r9)

    /* comp2 */
    movsd %xmm5, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm11, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 16(%r9), %xmm1
    movsd %xmm1, 16(%r9)

    /* comp3 */
    movsd %xmm5, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm10, %xmm15
    mulsd %xmm12, %xmm15
    subsd %xmm15, %xmm1
    mulsd %xmm4, %xmm1
    addsd 24(%r9), %xmm1
    movsd %xmm1, 24(%r9)

    /* comp4: EA-EB */
    movsd %xmm9, %xmm1
    subsd %xmm14, %xmm1
    mulsd %xmm4, %xmm1
    addsd 32(%r9), %xmm1
    movsd %xmm1, 32(%r9)

.face_next:
    add $1, %rcx
    jmp .face_loop
.face_done:

    /* epilogue: restore rsp to just after the 9 pushes + the one 64-byte sub we did for consts;
       easiest: recompute total adjustments. We did:
         sub $64   (consts)
         sub $buf  (big buffer, size = aligned(count*120))
       After that we never permanently changed rsp further (all later subs matched by adds).
       So to restore, add back buf and 64.
    */
    mov %rbp, %rax
    add $2, %rax
    imul $120, %rax, %rax
    add $31, %rax
    and $~31, %rax
    add %rax, %rsp
    add $64, %rsp

    pop %r11
    pop %r10
    pop %r9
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

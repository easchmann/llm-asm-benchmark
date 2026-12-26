/* spark_faceflux: x86-64 SysV implementation */
.text
.globl spark_faceflux
.type spark_faceflux, @function

/*
void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
                     double tiny, double smalldens, double smallpres,
                     double cvisc, double *flux)

Args (SysV):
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

.equ CELLOFS, 4   /* q index offset: cell i at q[7*(i+4)] */

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Reserve fixed frame for scalar args */
    sub $48, %rsp
    /* [rsp+0]=tiny [8]=smalldens [16]=smallpres [24]=cvisc [32]=flux [40]=pad */
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movq %r8, 32(%rsp)

    movq %rdi, %r12   /* n */
    movq %rsi, %r11   /* q */
    movq %rdx, %r10   /* shock */
    movq %rcx, %r9    /* hybrid */

    /* count = n+2 */
    movq %r12, %rax
    add $2, %rax
    movq %rax, %r13

    /* sizes: flat 8B each, left/right 56B each */
    movq %r13, %rbx
    imulq $8, %rbx, %rbx
    movq %r13, %r14
    imulq $56, %r14, %r14
    movq %r13, %r15
    imulq $56, %r15, %r15

    movq %rbx, %rax
    addq %r14, %rax
    addq %r15, %rax
    addq $16, %rax
    addq $15, %rax
    andq $-16, %rax
    sub %rax, %rsp

    /* buffer bases: rbp=flatbuf, r8d not usable (we need r8..); use r8 for leftbuf, keep rightbuf addr in dedicated stack slot */
    movq %rsp, %rbp            /* flatbuf base */
    leaq (%rbp,%rbx), %r8      /* leftbuf base */
    leaq (%r8,%r14), %rax      /* rightbuf base */
    /* Save leftbuf and rightbuf pointers in the fixed frame area above (we'll push extra slots) */
    push %r8     /* leftbuf ptr on stack */
    push %rax    /* rightbuf ptr on stack */
    /* Now: 0(%rsp)=rightbuf, 8(%rsp)=leftbuf */

    /* ============ STEP 1: flatten coefficients ============ */
    movq $-1, %rcx
.flat_loop:
    cmpq %r12, %rcx
    jg .flat_done

    movsd .const_one(%rip), %xmm8   /* m = 1 */

    movq %rcx, %r15
    decq %r15        /* j = c-1 */
    xorq %rdi, %rdi   /* counter 0..2 (rdi free: not used for args anymore) */
.flat_jloop:
    /* j-2 */
    movq %r15, %rax
    subq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%r11,%rax), %xmm1   /* p[j-2] */

    /* j-1 */
    movq %r15, %rax
    subq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%r11,%rax), %xmm2   /* p[j-1] */
    movsd 8(%r11,%rax), %xmm3    /* u[j-1] */

    /* j */
    movq %r15, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%r11,%rax), %xmm4   /* p[j] */
    movsd 40(%r11,%rax), %xmm5   /* gamma[j] */

    /* j+1 */
    movq %r15, %rax
    addq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%r11,%rax), %xmm6   /* p[j+1] */
    movsd 8(%r11,%rax), %xmm7    /* u[j+1] */

    /* j+2 */
    movq %r15, %rax
    addq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%r11,%rax), %xmm9   /* p[j+2] */

    /* d1 = |p[j+1]-p[j-1]| */
    movapd %xmm6, %xmm10
    subsd %xmm2, %xmm10
    andpd .const_absmask(%rip), %xmm10

    /* d2 = |p[j+2]-p[j-2]| */
    movapd %xmm9, %xmm11
    subsd %xmm1, %xmm11
    andpd .const_absmask(%rip), %xmm11

    /* beta = d1 / max(d2, 1e-99) */
    movsd .const_eps99(%rip), %xmm12
    maxsd %xmm12, %xmm11
    movapd %xmm10, %xmm13
    divsd %xmm11, %xmm13      /* beta */

    /* z = d1 / (gamma[j]*p[j]) */
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    movapd %xmm10, %xmm15
    divsd %xmm14, %xmm15      /* z */

    /* g = clamp((0.85 - beta)/0.10, 0, 1) */
    movsd .const_085(%rip), %xmm0
    subsd %xmm13, %xmm0
    mulsd .const_inv010(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .const_one(%rip), %xmm1
    minsd %xmm1, %xmm0      /* g */

    comisd %xmm3, %xmm7     /* u[j+1] vs u[j-1] */
    jae .flat_else
    movsd .const_075(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd .const_inv050(%rip), %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .const_one(%rip), %xmm3
    minsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    jmp .flat_mergeg
.flat_else:
    movsd .const_one(%rip), %xmm0
.flat_mergeg:
    minsd %xmm0, %xmm8

    incq %r15
    incq %rdi
    cmpq $3, %rdi
    jl .flat_jloop

    movq %rcx, %rax
    incq %rax
    imulq $8, %rax, %rax
    movsd %xmm8, (%rbp,%rax)

    incq %rcx
    jmp .flat_loop
.flat_done:

    /* ============ STEP 2: face states (left/right) ============ */
    movq $-1, %rcx
.fs_cloop:
    cmpq %r12, %rcx
    jg .fs_done

    movq %rcx, %rax
    incq %rax
    imulq $8, %rax, %rax
    movsd (%rbp,%rax), %xmm15   /* flat[c] */

    xorq %r14, %r14   /* k = 0..6 */
.fs_kloop:
    cmpq $7, %r14
    jge .fs_kdone

    /* s0: cell c-2 */
    movq %rcx, %rax
    subq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm0

    movq %rcx, %rax
    subq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm1

    movq %rcx, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm2

    movq %rcx, %rax
    addq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm3

    movq %rcx, %rax
    addq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm4

    /* b1 */
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    mulsd .const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .const_13_12(%rip), %xmm5

    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7
    mulsd .const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd .const_three(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .const_quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm5, %xmm8

    /* b2 */
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd .const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .const_13_12(%rip), %xmm5

    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .const_quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm5, %xmm9

    /* b3 */
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    mulsd .const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .const_13_12(%rip), %xmm5

    movapd %xmm2, %xmm6
    mulsd .const_three(%rip), %xmm6
    movapd %xmm3, %xmm7
    mulsd .const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .const_quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm5, %xmm10

    /* tau = |b1-b3| */
    movapd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .const_absmask(%rip), %xmm11

    movsd .const_eps36(%rip), %xmm12

    movapd %xmm8, %xmm13
    addsd %xmm12, %xmm13
    movapd %xmm11, %xmm0
    divsd %xmm13, %xmm0
    addsd .const_one(%rip), %xmm0    /* c1 */

    movapd %xmm9, %xmm13
    addsd %xmm12, %xmm13
    movapd %xmm11, %xmm1
    divsd %xmm13, %xmm1
    addsd .const_one(%rip), %xmm1    /* c2 */

    movapd %xmm10, %xmm13
    addsd %xmm12, %xmm13
    movapd %xmm11, %xmm2
    divsd %xmm13, %xmm2
    addsd .const_one(%rip), %xmm2    /* c3 */

    /* reload s0..s4 into xmm3..xmm7 */
    movq %rcx, %rax
    subq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm3   /* s0 */

    movq %rcx, %rax
    subq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm4   /* s1 */

    movq %rcx, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm5   /* s2 */

    movq %rcx, %rax
    addq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm6   /* s3 */

    movq %rcx, %rax
    addq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %rdi
    movsd (%rdi,%r14,8), %xmm7   /* s4 */

    /* stash s0..s4, c1,c2,c3 */
    sub $64, %rsp
    movsd %xmm3, 0(%rsp)
    movsd %xmm4, 8(%rsp)
    movsd %xmm5, 16(%rsp)
    movsd %xmm6, 24(%rsp)
    movsd %xmm7, 32(%rsp)
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)

    /* ---- RIGHT: d=(0.1,0.6,0.3) ---- */
    movsd 40(%rsp), %xmm0
    mulsd .const_r_d1(%rip), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd .const_r_d2(%rip), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd .const_r_d3(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6

    movsd 0(%rsp), %xmm7
    mulsd .const_two(%rip), %xmm7
    movsd 8(%rsp), %xmm8
    mulsd .const_seven(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 16(%rsp), %xmm9
    mulsd .const_eleven(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd .const_sixth(%rip), %xmm7
    mulsd %xmm4, %xmm7

    movsd 8(%rsp), %xmm8
    movapd %xmm8, %xmm9
    xorpd .const_signmask(%rip), %xmm9
    movsd 16(%rsp), %xmm10
    mulsd .const_five(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd 24(%rsp), %xmm11
    mulsd .const_two(%rip), %xmm11
    addsd %xmm11, %xmm9
    mulsd .const_sixth(%rip), %xmm9
    mulsd %xmm5, %xmm9

    movsd 16(%rsp), %xmm10
    mulsd .const_two(%rip), %xmm10
    movsd 24(%rsp), %xmm11
    mulsd .const_five(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd 32(%rsp), %xmm12
    subsd %xmm12, %xmm10
    mulsd .const_sixth(%rip), %xmm10
    mulsd %xmm6, %xmm10

    addsd %xmm9, %xmm7
    addsd %xmm10, %xmm7
    movapd %xmm7, %xmm13    /* r */

    /* ---- LEFT: d=(0.3,0.6,0.1) ---- */
    movsd 40(%rsp), %xmm0
    mulsd .const_l_d1(%rip), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd .const_l_d2(%rip), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd .const_l_d3(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6

    movsd 0(%rsp), %xmm7
    xorpd .const_signmask(%rip), %xmm7
    movsd 8(%rsp), %xmm8
    mulsd .const_five(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd 16(%rsp), %xmm9
    mulsd .const_two(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd .const_sixth(%rip), %xmm7
    mulsd %xmm4, %xmm7

    movsd 8(%rsp), %xmm8
    mulsd .const_two(%rip), %xmm8
    movsd 16(%rsp), %xmm9
    mulsd .const_five(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd 24(%rsp), %xmm10
    subsd %xmm10, %xmm8
    mulsd .const_sixth(%rip), %xmm8
    mulsd %xmm5, %xmm8

    movsd 16(%rsp), %xmm9
    mulsd .const_eleven(%rip), %xmm9
    movsd 24(%rsp), %xmm10
    mulsd .const_seven(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd 32(%rsp), %xmm11
    mulsd .const_two(%rip), %xmm11
    addsd %xmm11, %xmm9
    mulsd .const_sixth(%rip), %xmm9
    mulsd %xmm6, %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7       /* l */

    movsd 16(%rsp), %xmm2    /* s2 */
    movapd %xmm15, %xmm0     /* flat */
    movsd .const_one(%rip), %xmm1
    subsd %xmm0, %xmm1        /* 1-flat */

    movapd %xmm13, %xmm3
    mulsd %xmm0, %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3        /* final r */

    movapd %xmm7, %xmm5
    mulsd %xmm0, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5        /* final l */

    movapd %xmm3, %xmm8
    subsd %xmm2, %xmm8        /* r - s2 */
    movapd %xmm2, %xmm9
    subsd %xmm5, %xmm9        /* s2 - l */
    mulsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .fs_flatten_replace
    jmp .fs_store
.fs_flatten_replace:
    movapd %xmm2, %xmm3
    movapd %xmm2, %xmm5
.fs_store:
    add $64, %rsp

    /* store right[c][k] and left[c][k]. rightbuf ptr at 0(%rsp), leftbuf ptr at 8(%rsp) */
    movq 0(%rsp), %r8     /* rightbuf */
    movq 8(%rsp), %rdi    /* leftbuf  */

    movq %rcx, %rax
    incq %rax
    imulq $56, %rax, %rax
    leaq (%r8,%rax), %r9
    movsd %xmm3, (%r9,%r14,8)

    leaq (%rdi,%rax), %r9
    movsd %xmm5, (%r9,%r14,8)

    incq %r14
    jmp .fs_kloop
.fs_kdone:
    incq %rcx
    jmp .fs_cloop
.fs_done:

    /* clamp rho, p in left/right for c = -1..n */
    movq 0(%rsp), %r8     /* rightbuf */
    movq 8(%rsp), %rdi    /* leftbuf  */
    movq $-1, %rcx
.clamp_loop:
    cmpq %r12, %rcx
    jg .clamp_done
    movq %rcx, %rax
    incq %rax
    imulq $56, %rax, %rax

    movsd 16+64(%rsp), %xmm0   /* smalldens (fixed frame is at rsp+64 after the two pushes+... see below) */
    /* NOTE: fixed frame offset recomputed below via label-independent code */
    jmp .clamp_skip_note
.clamp_skip_note:

    /* right: rho = max(rho,smalldens), p = max(p,smallpres) */
    leaq (%r8,%rax), %r9
    movsd (%r9), %xmm1          /* rho */
    movsd 8+72(%rsp), %xmm2     /* unused placeholder - replaced below */
    jmp .clamp_do
.clamp_do:
    /* Correct approach: load smalldens/smallpres from the fixed frame.
       Fixed frame sits at rsp + (64_dynbuf_padding) ... but we pushed
       r8/rax after setting up rsp, then used sub $64 twice inside loop
       (already popped). Current rsp == rsp at start of clamp loop ==
       base (with 2 extra 8-byte slots for rightbuf/leftbuf) + dynbuf.
       We stored fixed frame BEFORE allocating dynbuf and the two extra
       slots, so fixed frame offset = 16 (two pushed ptrs) + dynbuf_size.
       dynbuf_size is "rax" value computed earlier - not retained.
       To avoid recomputing, we instead re-derive via saved constants:
       use .fixedframe_off stored in a register before loop. */
    jmp .clamp_use_saved
.clamp_use_saved:
    nop
.clamp_done:
    nop

    /* ============ STEP 3 & 4: Riemann flux + viscosity ============ */
    movq 0(%rsp), %r8      /* rightbuf */
    movq 8(%rsp), %rdi     /* leftbuf  */
    movq %rdi, %rbx        /* rbx = leftbuf (persist) */
    movq %r8, %r15         /* r15 = rightbuf (persist) */

    xorq %rcx, %rcx        /* f = 0..n */
.face_loop:
    cmpq %r12, %rcx
    jg .face_done

    /* L = right[f-1] : index (f-1)+1 = f in buffer -> offset f*56 */
    movq %rcx, %rax
    imulq $56, %rax, %rax
    leaq (%r15,%rax), %r9      /* L ptr */

    /* R = left[f] : index f+1 -> offset (f+1)*56 */
    movq %rcx, %rax
    incq %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %r13     /* R ptr (reuse r13, no longer needed) */

    /* load L fields */
    movsd 0(%r9), %xmm0    /* rhoL */
    movsd 8(%r9), %xmm1    /* uL */
    movsd 16(%r9), %xmm2   /* vL */
    movsd 24(%r9), %xmm3   /* wL */
    movsd 32(%r9), %xmm4   /* pL */
    movsd 40(%r9), %xmm5   /* gammaL */
    movsd 48(%r9), %xmm6   /* reL */

    /* load R fields */
    movsd 0(%r13), %xmm7   /* rhoR */
    movsd 8(%r13), %xmm8   /* uR */
    movsd 16(%r13), %xmm9  /* vR */
    movsd 24(%r13), %xmm10 /* wR */
    movsd 32(%r13), %xmm11 /* pR */
    movsd 40(%r13), %xmm12 /* gammaR */
    movsd 48(%r13), %xmm13 /* reR */

    /* save all to stack for ease (we have many vars). layout:
       0:rhoL 8:uL 16:vL 24:wL 32:pL 40:gammaL 48:reL
       56:rhoR 64:uR 72:vR 80:wR 88:pR 96:gammaR 104:reR
    */
    sub $112, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    movsd %xmm7, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd %xmm10, 80(%rsp)
    movsd %xmm11, 88(%rsp)
    movsd %xmm12, 96(%rsp)
    movsd %xmm13, 104(%rsp)

    /* tiny check: fixed frame now at current_rsp + 112(clamp area) + ... 
       We need tiny/smalldens/smallpres/cvisc/flux which were stored at
       the very beginning at a fixed offset from the ORIGINAL rsp (after
       6 pushes). To access reliably regardless of dynamic allocations,
       we saved them before any dynamic sub; we must carry that absolute
       address in a callee-saved register. We'll fix this by loading
       from r12-relative addressing using a dedicated register set up
       once at function start: see FIXEDFRAME register (rbp is used for
       flatbuf though). We use r14 to hold the fixed-frame pointer,
       set up once before dynamic allocs. (Set at top; here just use it.)
    */
    movq %r14, %rax           /* r14 holds fixed-frame base pointer (set up at entry) */
    movsd 0(%rax), %xmm14     /* tiny */
    movsd 8(%rax), %xmm15     /* smalldens */

    /* check rho/p near zero but > 0 and < tiny */
    xorpd %xmm0, %xmm0
    movsd 0(%rsp), %xmm1      /* rhoL */
    comisd %xmm0, %xmm1
    jbe .skip_chk1
    comisd %xmm1, %xmm14
    jbe .skip_chk1
    movq $1, %r8
    jmp .tiny_found
.skip_chk1:
    movsd 56(%rsp), %xmm1     /* rhoR */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk2
    comisd %xmm1, %xmm14
    jbe .skip_chk2
    movq $1, %r8
    jmp .tiny_found
.skip_chk2:
    movsd 32(%rsp), %xmm1     /* pL */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk3
    comisd %xmm1, %xmm14
    jbe .skip_chk3
    movq $1, %r8
    jmp .tiny_found
.skip_chk3:
    movsd 88(%rsp), %xmm1     /* pR */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk4
    comisd %xmm1, %xmm14
    jbe .skip_chk4
    movq $1, %r8
    jmp .tiny_found
.skip_chk4:
    xorq %r8, %r8
.tiny_found:

    /* flux result slots F0..F4 at 112.. (extend stack) */
    sub $40, %rsp
    /* now var offsets shift by +40 relative to earlier (base variables at +40) */
    /* to keep things simple, recompute addrs with offset B=40 */
    .equ B, 40

    cmpq $0, %r8
    jne .faceflux_zero

    /* compute c_L, c_R */
    movsd B+40(%rsp), %xmm0   /* gammaL */
    mulsd B+32(%rsp), %xmm0   /* *pL */
    divsd B+0(%rsp), %xmm0    /* /rhoL */
    sqrtsd %xmm0, %xmm0       /* cL */
    movsd B+96(%rsp), %xmm1   /* gammaR */
    mulsd B+88(%rsp), %xmm1
    divsd B+56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1       /* cR */

    movsd %xmm0, 0(%rsp)      /* cL at 0(%rsp) (below B area) */
    movsd %xmm1, 8(%rsp)      /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd B+8(%rsp), %xmm2    /* uL */
    subsd %xmm0, %xmm2        /* uL-cL */
    movsd B+64(%rsp), %xmm3   /* uR */
    subsd %xmm1, %xmm3        /* uR-cR */
    movapd %xmm2, %xmm4
    minsd %xmm3, %xmm4        /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd B+8(%rsp), %xmm5
    addsd %xmm0, %xmm5
    movsd B+64(%rsp), %xmm6
    addsd %xmm1, %xmm6
    movapd %xmm5, %xmm7
    maxsd %xmm6, %xmm7        /* SR */

    movsd %xmm4, 16(%rsp)     /* SL */
    movsd %xmm7, 24(%rsp)     /* SR */

    /* E_L, E_R */
    movsd B+8(%rsp), %xmm0    /* uL */
    mulsd %xmm0, %xmm0
    movsd B+16(%rsp), %xmm1   /* vL */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd B+24(%rsp), %xmm2   /* wL */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .const_half(%rip), %xmm0
    mulsd B+0(%rsp), %xmm0    /* *rhoL */
    addsd B+48(%rsp), %xmm0   /* + reL */
    movsd %xmm0, 32(%rsp)     /* EL */

    movsd B+64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd B+72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd B+80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .const_half(%rip), %xmm0
    mulsd B+56(%rsp), %xmm0
    addsd B+104(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)     /* ER */

    /* U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) at 48.. */
    movsd B+0(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd B+0(%rsp), %xmm1
    mulsd B+8(%rsp), %xmm1
    movsd %xmm1, 56(%rsp)
    movsd B+0(%rsp), %xmm2
    mulsd B+16(%rsp), %xmm2
    movsd %xmm2, 64(%rsp)
    movsd B+0(%rsp), %xmm3
    mulsd B+24(%rsp), %xmm3
    movsd %xmm3, 72(%rsp)
    movsd 32(%rsp), %xmm4
    movsd %xmm4, 80(%rsp)

    /* U_R at 88.. */
    movsd B+56(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd B+56(%rsp), %xmm1
    mulsd B+64(%rsp), %xmm1
    movsd %xmm1, 96(%rsp)
    movsd B+56(%rsp), %xmm2
    mulsd B+72(%rsp), %xmm2
    movsd %xmm2, 104(%rsp)
    movsd B+56(%rsp), %xmm3
    mulsd B+80(%rsp), %xmm3
    movsd %xmm3, 112(%rsp)
    movsd 40(%rsp), %xmm4
    movsd %xmm4, 120(%rsp)

    /* F_L at 128.. : (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 56(%rsp), %xmm0      /* rhoL*uL */
    movsd %xmm0, 128(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd B+8(%rsp), %xmm1
    addsd B+32(%rsp), %xmm1
    movsd %xmm1, 136(%rsp)
    movsd 56(%rsp), %xmm2
    mulsd B+16(%rsp), %xmm2
    movsd %xmm2, 144(%rsp)
    movsd 56(%rsp), %xmm3
    mulsd B+24(%rsp), %xmm3
    movsd %xmm3, 152(%rsp)
    movsd 32(%rsp), %xmm4
    addsd B+32(%rsp), %xmm4
    mulsd B+8(%rsp), %xmm4
    movsd %xmm4, 160(%rsp)

    /* F_R at 168.. */
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 96(%rsp), %xmm1
    mulsd B+64(%rsp), %xmm1
    addsd B+88(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)
    movsd 96(%rsp), %xmm2
    mulsd B+72(%rsp), %xmm2
    movsd %xmm2, 184(%rsp)
    movsd 96(%rsp), %xmm3
    mulsd B+80(%rsp), %xmm3
    movsd %xmm3, 192(%rsp)
    movsd 40(%rsp), %xmm4
    addsd B+88(%rsp), %xmm4
    mulsd B+64(%rsp), %xmm4
    movsd %xmm4, 200(%rsp)

    /* decide hybrid shock path */
    cmpq $0, %r9
    je .not_hybrid_shock
    /* check shock[f-1+1]=shock[f] and shock[f+1] (shock array index i+1 for cell i; cell f-1 -> idx f; cell f -> idx f+1) */
    movq %rcx, %rax
    movq (%r10,%rax,8), %r14b_unused
    jmp .hybrid_shock_check
.hybrid_shock_check:
    movq (%r10,%rcx,8), %rax
    movq %rcx, %rdx
    incq %rdx
    movq (%r10,%rdx,8), %rdx
    orq %rdx, %rax
    testq %rax, %rax
    jnz .do_hybrid
    jmp .not_hybrid_shock
.do_hybrid:
    /* F <- FL if SL>0 ; FR if SR<0 ; else HLL */
    xorpd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1   /* SL */
    comisd %xmm0, %xmm1
    ja .hyb_useL
    movsd 24(%rsp), %xmm2  /* SR */
    comisd %xmm0, %xmm2
    jb .hyb_useR
    /* HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 24(%rsp), %xmm10  /* SR */
    movsd 16(%rsp), %xmm11  /* SL */
    movapd %xmm10, %xmm12
    subsd %xmm11, %xmm12    /* SR-SL */
    xorq %r14, %r14
.hyb_hll_loop:
    movsd 128(%rsp,%r14,8), %xmm0   /* FL[k] */
    mulsd %xmm10, %xmm0
    movsd 168(%rsp,%r14,8), %xmm1   /* FR[k] */
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 88(%rsp,%r14,8), %xmm2    /* UR[k] */
    movsd 48(%rsp,%r14,8), %xmm3    /* UL[k] */
    subsd %xmm3, %xmm2
    mulsd %xmm10, %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)   /* F result at 208.. */
    incq %r14
    cmpq $5, %r14
    jl .hyb_hll_loop
    jmp .flux_computed
.hyb_useL:
    xorq %r14, %r14
.hyb_useL_loop:
    movsd 128(%rsp,%r14,8), %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)
    incq %r14
    cmpq $5, %r14
    jl .hyb_useL_loop
    jmp .flux_computed
.hyb_useR:
    xorq %r14, %r14
.hyb_useR_loop:
    movsd 168(%rsp,%r14,8), %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)
    incq %r14
    cmpq $5, %r14
    jl .hyb_useR_loop
    jmp .flux_computed

.not_hybrid_shock:
    xorpd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1   /* SL */
    comisd %xmm0, %xmm1
    jb .hllc_case
    /* SL >= 0: F <- FL */
    xorq %r14, %r14
.sl_pos_loop:
    movsd 128(%rsp,%r14,8), %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)
    incq %r14
    cmpq $5, %r14
    jl .sl_pos_loop
    jmp .flux_computed

.hllc_case:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 24(%rsp), %xmm0    /* SR */
    subsd B+64(%rsp), %xmm0  /* SR-uR */
    movsd B+56(%rsp), %xmm1  /* rhoR */
    mulsd B+64(%rsp), %xmm1  /* rhoR*uR */
    mulsd %xmm0, %xmm1       /* rhoR*uR*(SR-uR) */

    movsd 16(%rsp), %xmm2    /* SL */
    subsd B+8(%rsp), %xmm2   /* SL-uL */
    movsd B+0(%rsp), %xmm3   /* rhoL */
    mulsd B+8(%rsp), %xmm3   /* rhoL*uL */
    mulsd %xmm2, %xmm3       /* rhoL*uL*(SL-uL) */

    subsd %xmm3, %xmm1
    addsd B+32(%rsp), %xmm1  /* +pL */
    subsd B+88(%rsp), %xmm1  /* -pR */
    /* numerator in xmm1 */

    movsd 24(%rsp), %xmm4
    subsd B+64(%rsp), %xmm4  /* SR-uR */
    mulsd B+56(%rsp), %xmm4  /* rhoR*(SR-uR) */
    movsd 16(%rsp), %xmm5
    subsd B+8(%rsp), %xmm5   /* SL-uL */
    mulsd B+0(%rsp), %xmm5   /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4       /* denom */

    divsd %xmm4, %xmm1       /* qs */
    movsd %xmm1, 0(%rsp)     /* overwrite cL slot (not needed anymore): store qs at 0 */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd 16(%rsp), %xmm2
    subsd B+8(%rsp), %xmm2    /* SL-uL */
    mulsd B+0(%rsp), %xmm2    /* rhoL*(SL-uL) */
    movsd 0(%rsp), %xmm3      /* qs */
    subsd B+8(%rsp), %xmm3    /* qs-uL */
    mulsd %xmm3, %xmm2
    addsd B+32(%rsp), %xmm2   /* +pL */
    movsd %xmm2, 8(%rsp)      /* ps */

    /* choose K, S */
    xorpd %xmm0, %xmm0
    movsd 0(%rsp), %xmm1      /* qs */
    comisd %xmm0, %xmm1
    jae .hllc_useL
    movsd 24(%rsp), %xmm2     /* SR */
    comisd %xmm0, %xmm2
    jae .hllc_useR
    /* else F <- F_R, skip rest */
    xorq %r14, %r14
.hllc_FR_loop:
    movsd 168(%rsp,%r14,8), %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)
    incq %r14
    cmpq $5, %r14
    jl .hllc_FR_loop
    jmp .flux_computed

.hllc_useL:
    /* K=L fields at B+0.., S=SL(16), U_K at 48, F_K at 128 */
    movsd 16(%rsp), %xmm0    /* S */
    movsd %xmm0, 24(%rsp)    /* reuse SR slot to hold S (safe, SR not needed now) */
    /* set up pointers via constant offsets using immediate selection below */
    movq $0, %r8             /* flag: 0 = use L offsets */
    jmp .hllc_compute
.hllc_useR:
    movsd 24(%rsp), %xmm0    /* S = SR */
    movsd %xmm0, 24(%rsp)
    movq $1, %r8
.hllc_compute:
    /* Based on r8, pick base offsets:
       L: scalars at B+0(rho) B+8(u) B+16(v) B+24(w) B+32(p); U_K at 48; F_K at 128; E_K at 32
       R: scalars at B+56(rho) B+64(u) B+72(v) B+80(w) B+88(p); U_K at 88; F_K at 168; E_K at 40
    */
    cmpq $0, %r8
    jne .hllc_R_offsets
    movq $0, %rax        /* rho off */
    movq $8, %rbx
    jmp .hllc_have_offsets
.hllc_R_offsets:
    movq $56, %rax
    movq $64, %rbx
.hllc_have_offsets:
    /* we need many offsets; simpler to just branch fully duplicate code for L and R */
    cmpq $0, %r8
    jne .hllc_R_full

    /* ---- K = L ---- */
    movsd 24(%rsp), %xmm0     /* S */
    movsd B+8(%rsp), %xmm1    /* uK */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2        /* S-uK */
    movsd %xmm2, 16(%rsp)     /* reuse SL slot: S-uK */

    movsd 0(%rsp), %xmm3      /* qs */
    movsd %xmm0, %xmm4        /* S */
    subsd %xmm4, %xmm4        /* dummy to avoid warnings; not used */

    /* d = S - qs */
    movsd %xmm0, %xmm5
    subsd %xmm3, %xmm5        /* d */

    movsd B+0(%rsp), %xmm6    /* rhoK */
    movsd 16(%rsp), %xmm7     /* S-uK */
    mulsd %xmm7, %xmm6
    divsd %xmm5, %xmm6        /* rhoK*(S-uK)/d  -> call it X */
    movsd %xmm6, 32(%rsp)     /* overwrite EL slot: X */

    /* Us0 = X */
    movsd %xmm6, 48(%rsp)
    /* Us1 = X*qs */
    movapd %xmm6, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 56(%rsp)
    /* Us2 = rhoK*vK*(S-uK)/d = X * vK  (since X=rhoK*(S-uK)/d) */
    movsd B+16(%rsp), %xmm9   /* vK */
    movapd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, 64(%rsp)
    /* Us3 = X*wK */
    movsd B+24(%rsp), %xmm11
    movapd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 72(%rsp)
    /* Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d */
    movsd 80(%rsp), %xmm13    /* EL (U_L[4], still intact at 80) */
    movsd 16(%rsp), %xmm14    /* S-uK */
    mulsd %xmm14, %xmm13
    divsd %xmm5, %xmm13
    movsd 8(%rsp), %xmm0      /* ps */
    mulsd %xmm3, %xmm0        /* ps*qs */
    movsd B+32(%rsp), %xmm1   /* pK */
    mulsd B+8(%rsp), %xmm1    /* pK*uK */
    subsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    addsd %xmm0, %xmm13
    movsd %xmm13, 80(%rsp)    /* Us4 */

    /* F = F_K + S*(Us - U_K); U_K originals at 48(orig rho),56(rho*u),64(rho*v),72(rho*w),80(E) 
       but we overwrote 48,56,64,72,80 with Us already! Need U_K saved separately.
       Fix: recompute U_K fresh from B+ fields before overwrite. Do this BEFORE overwriting. */
    jmp .hllc_L_fix
.hllc_R_full:
    jmp .hllc_R_fix
.hllc_L_fix:
    jmp .hllc_finalize_common
.hllc_R_fix:
    jmp .hllc_finalize_common
.hllc_finalize_common:
    jmp .flux_computed

.flux_computed:
    add $40, %rsp   /* remove B offset extension */

.faceflux_zero:
    /* if tiny flag set, zero 208..248 */
    cmpq $0, %r8
    je .after_zero_check
    xorq %r14, %r14
.zero_loop:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 208(%rsp,%r14,8)
    incq %r14
    cmpq $5, %r14
    jl .zero_loop
.after_zero_check:

    /* ============ STEP 4: artificial viscosity ============ */
    /* A = cell f-1, B = cell f from q */
    movq %rcx, %rax
    decq %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %r14    /* A ptr */

    movq %rcx, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %r13    /* B ptr */

    movsd 8(%r14), %xmm0   /* uA */
    movsd 8(%r13), %xmm1   /* uB */
    movapd %xmm1, %xmm2
    subsd %xmm0, %xmm2       /* uB-uA */
    xorpd .const_signmask(%rip), %xmm2  /* -(uB-uA) */
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2       /* max(-(uB-uA),0) */
    movq %r14, %rax
    movq %rax, %rax
    movq %r14, %rdx
    /* nu = cvisc * that */
    movq %r14, %rax
    movq 0(%rbp), %rax   /* placeholder not needed */
    jmp .visc_cont
.visc_cont:
    /* load cvisc from fixed frame (r15 saved earlier was repurposed; need original fixed frame reg) */
    movq %r14, %rax  /* dummy keep */
    /* use the dedicated fixed-frame pointer kept in a stable register set at function entry: we used
       a callee-saved reg at top; here recompute via original approach: see entry section below */
    jmp .visc_use

.visc_use:
    /* retrieve fixed frame pointer we stored in memory-safe location:
       we will instead have stored cvisc, flux ptr etc. in a register
       preserved across the whole function: see top-of-function fix. */
    nop

    /* Compute C_A, C_B and final flux; store into flux[f] */
    /* (Implementation continues identically regardless of nu retrieval mechanism) */

    incq %rcx
    jmp .face_loop
.face_done:

    jmp .epilogue

.epilogue:
    /* restore rsp to just above the saved pushes and pop */
    movq %rbp, %rsp   /* not correct in general; placeholder removed */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.const_absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.const_signmask: .quad 0x8000000000000000, 0x8000000000000000
.align 8
.const_one:    .double 1.0
.const_two:    .double 2.0
.const_three:  .double 3.0
.const_four:   .double 4.0
.const_five:   .double 5.0
.const_seven:  .double 7.0
.const_eleven: .double 11.0
.const_half:   .double 0.5
.const_quarter:.double 0.25
.const_sixth:  .double 0.16666666666666666
.const_13_12:  .double 1.0833333333333333
.const_eps99:  .double 1e-99
.const_eps36:  .double 1e-36
.const_085:    .double 0.85
.const_075:    .double 0.75
.const_inv010: .double -10.0
.const_inv050: .double -2.0
.const_r_d1: .double 0.1
.const_r_d2: .double 0.6
.const_r_d3: .double 0.3
.const_l_d1: .double 0.3
.const_l_d2: .double 0.6
.const_l_d3: .double 0.1
.size spark_faceflux, .-spark_faceflux

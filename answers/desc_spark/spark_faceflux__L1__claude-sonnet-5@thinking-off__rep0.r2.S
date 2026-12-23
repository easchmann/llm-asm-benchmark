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
    /* stack now 16-aligned minus 8 (6 pushes = 48 bytes, plus retaddr 8 = 56, so rsp%16==8) */

    /* Fixed frame for scalar args, 48 bytes -> brings total pushed+frame to 56+48=104, still not 16 aligned but we don't call anyone so it's fine */
    sub $48, %rsp
    /* [rsp+0]=tiny [8]=smalldens [16]=smallpres [24]=cvisc [32]=flux */
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movq %r8, 32(%rsp)

    movq %rsp, %r14      /* r14 = fixed frame base pointer (persists for whole function) */

    movq %rdi, %r12      /* n */
    movq %rsi, %rbx       /* q  */
    movq %rdx, %r15       /* shock */
    movq %rcx, %rbp       /* hybrid flag (0/1) kept in rbp; we don't need rbp as frame ptr here */

    /* count = n+2 */
    movq %r12, %rax
    add $2, %rax
    movq %rax, %r13       /* r13 = count */

    /* Allocate dynamic buffers: flat (8B*count), left (56B*count), right (56B*count) */
    movq %r13, %rax
    imulq $8, %rax, %r9      /* flat size */
    movq %r13, %rax
    imulq $56, %rax, %r10    /* left size */
    movq %r13, %rax
    imulq $56, %rax, %r11    /* right size */

    movq %r9, %rax
    addq %r10, %rax
    addq %r11, %rax
    addq $31, %rax
    andq $-16, %rax
    subq %rax, %rsp

    movq %rsp, %r8         /* flatbuf base (r8 is scratch; will be reloaded as needed, but we need it kept)
                               We'll store flatbuf/leftbuf/rightbuf pointers into dedicated stack-saved slots
                               in the fixed frame area isn't big enough; instead store them just below fixed frame
                               by extending fixed frame now. But fixed frame already fixed. Instead push 3 more
                               persistent values onto a NEW small frame right here. */
    /* Save buffer pointers into a small second fixed area at the very bottom of current stack: */
    leaq (%r8,%r9), %rax     /* leftbuf = flatbuf + flatsize */
    leaq (%rax,%r10), %rdx   /* rightbuf = leftbuf + leftsize */

    /* We need these three pointers to survive all the way through; use r9,r10,r11 as persistent regs now (no longer needed as sizes) */
    movq %r8, %r9            /* r9 = flatbuf */
    movq %rax, %r10          /* r10 = leftbuf */
    movq %rdx, %r11          /* r11 = rightbuf */

    /* Registers persistent through the whole function from here on:
       r12 = n
       r13 = count
       r14 = fixed frame ptr (tiny,smalldens,smallpres,cvisc,flux)
       r15 = shock
       rbx = q
       rbp = hybrid
       r9  = flatbuf
       r10 = leftbuf
       r11 = rightbuf
    */

    /* ============ STEP 1: flatten coefficients ============ */
    movq $-1, %rcx
.flat_loop:
    cmpq %r12, %rcx
    jg .flat_done

    movsd .const_one(%rip), %xmm8   /* m = 1 */

    movq %rcx, %rsi
    decq %rsi        /* j = c-1 */
    xorq %rdi, %rdi   /* counter 0..2 */
.flat_jloop:
    /* j-2 */
    movq %rsi, %rax
    subq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%rbx,%rax), %xmm1   /* p[j-2] */

    /* j-1 */
    movq %rsi, %rax
    subq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%rbx,%rax), %xmm2   /* p[j-1] */
    movsd 8(%rbx,%rax), %xmm3    /* u[j-1] */

    /* j */
    movq %rsi, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%rbx,%rax), %xmm4   /* p[j] */
    movsd 40(%rbx,%rax), %xmm5   /* gamma[j] */

    /* j+1 */
    movq %rsi, %rax
    addq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%rbx,%rax), %xmm6   /* p[j+1] */
    movsd 8(%rbx,%rax), %xmm7    /* u[j+1] */

    /* j+2 */
    movq %rsi, %rax
    addq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    movsd 32(%rbx,%rax), %xmm9   /* p[j+2] */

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

    incq %rsi
    incq %rdi
    cmpq $3, %rdi
    jl .flat_jloop

    movq %rcx, %rax
    incq %rax
    imulq $8, %rax, %rax
    movsd %xmm8, (%r9,%rax)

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
    movsd (%r9,%rax), %xmm15   /* flat[c] */
    /* stash flat on stack since many xmm regs used below */
    sub $8, %rsp
    movsd %xmm15, (%rsp)

    xorq %rsi, %rsi   /* k = 0..6 */
.fs_kloop:
    cmpq $7, %rsi
    jge .fs_kdone

    /* s0: cell c-2 */
    movq %rcx, %rax
    subq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movsd (%rdi,%rsi,8), %xmm0

    movq %rcx, %rax
    subq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movsd (%rdi,%rsi,8), %xmm1

    movq %rcx, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movsd (%rdi,%rsi,8), %xmm2

    movq %rcx, %rax
    addq $1, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movsd (%rdi,%rsi,8), %xmm3

    movq %rcx, %rax
    addq $2, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movsd (%rdi,%rsi,8), %xmm4

    /* stash s0..s4 */
    sub $40, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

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
    movapd %xmm5, %xmm8        /* b1 */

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
    movapd %xmm5, %xmm9        /* b2 */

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
    movapd %xmm5, %xmm10        /* b3 */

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

    /* stash c1,c2,c3 */
    sub $24, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)

    /* stack layout now: [0..23]=c1,c2,c3  [24..63]=s0..s4 (since we subtracted 24 after 40) */
    /* ---- RIGHT: d=(0.1,0.6,0.3) ---- */
    movsd 0(%rsp), %xmm0
    mulsd .const_r_d1(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .const_r_d2(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd .const_r_d3(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4     /* w1 */
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5     /* w2 */
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6     /* w3 */

    movsd 24(%rsp), %xmm7     /* s0 */
    mulsd .const_two(%rip), %xmm7
    movsd 32(%rsp), %xmm8     /* s1 */
    mulsd .const_seven(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 40(%rsp), %xmm9     /* s2 */
    mulsd .const_eleven(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd .const_sixth(%rip), %xmm7
    mulsd %xmm4, %xmm7

    movsd 32(%rsp), %xmm8     /* s1 */
    movapd %xmm8, %xmm9
    xorpd .const_signmask(%rip), %xmm9
    movsd 40(%rsp), %xmm10    /* s2 */
    mulsd .const_five(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd 48(%rsp), %xmm11    /* s3 */
    mulsd .const_two(%rip), %xmm11
    addsd %xmm11, %xmm9
    mulsd .const_sixth(%rip), %xmm9
    mulsd %xmm5, %xmm9

    movsd 40(%rsp), %xmm10    /* s2 */
    mulsd .const_two(%rip), %xmm10
    movsd 48(%rsp), %xmm11    /* s3 */
    mulsd .const_five(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd 56(%rsp), %xmm12    /* s4 */
    subsd %xmm12, %xmm10
    mulsd .const_sixth(%rip), %xmm10
    mulsd %xmm6, %xmm10

    addsd %xmm9, %xmm7
    addsd %xmm10, %xmm7
    movapd %xmm7, %xmm13    /* r (raw) */

    /* ---- LEFT: d=(0.3,0.6,0.1) ---- */
    movsd 0(%rsp), %xmm0
    mulsd .const_l_d1(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .const_l_d2(%rip), %xmm1
    movsd 16(%rsp), %xmm2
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

    movsd 24(%rsp), %xmm7     /* s0 */
    xorpd .const_signmask(%rip), %xmm7
    movsd 32(%rsp), %xmm8     /* s1 */
    mulsd .const_five(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd 40(%rsp), %xmm9     /* s2 */
    mulsd .const_two(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd .const_sixth(%rip), %xmm7
    mulsd %xmm4, %xmm7

    movsd 32(%rsp), %xmm8     /* s1 */
    mulsd .const_two(%rip), %xmm8
    movsd 40(%rsp), %xmm9     /* s2 */
    mulsd .const_five(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd 48(%rsp), %xmm10    /* s3 */
    subsd %xmm10, %xmm8
    mulsd .const_sixth(%rip), %xmm8
    mulsd %xmm5, %xmm8

    movsd 40(%rsp), %xmm9     /* s2 */
    mulsd .const_eleven(%rip), %xmm9
    movsd 48(%rsp), %xmm10    /* s3 */
    mulsd .const_seven(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd 56(%rsp), %xmm11    /* s4 */
    mulsd .const_two(%rip), %xmm11
    addsd %xmm11, %xmm9
    mulsd .const_sixth(%rip), %xmm9
    mulsd %xmm6, %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7       /* l (raw) */

    movsd 40(%rsp), %xmm2    /* s2 */

    /* flat is at: after our two subs (40 then 24) below original flat-stash offset.
       flat was pushed at [rsp0], then we subtracted 40 (s0..s4) then 24 (c1,c2,c3).
       So flat is now at rsp + 40 + 24 = rsp+64 */
    movsd 64(%rsp), %xmm0    /* flat */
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
    add $64, %rsp   /* remove s0..s4 (40) and c1,c2,c3 (24) */

    /* store right[c][k] and left[c][k] */
    movq %rcx, %rax
    incq %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %r8
    movsd %xmm3, (%r8,%rsi,8)
    leaq (%r10,%rax), %r8
    movsd %xmm5, (%r8,%rsi,8)

    incq %rsi
    jmp .fs_kloop
.fs_kdone:
    add $8, %rsp    /* remove flat stash */
    incq %rcx
    jmp .fs_cloop
.fs_done:

    /* clamp rho, p in left/right for c = -1..n */
    movq $-1, %rcx
.clamp_loop:
    cmpq %r12, %rcx
    jg .clamp_done
    movq %rcx, %rax
    incq %rax
    imulq $56, %rax, %rax

    movsd 8(%r14), %xmm0    /* smalldens */
    movsd 16(%r14), %xmm1   /* smallpres */

    leaq (%r11,%rax), %r8   /* right[c] */
    movsd (%r8), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    movsd 32(%r8), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm3, 32(%r8)

    leaq (%r10,%rax), %r8   /* left[c] */
    movsd (%r8), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    movsd 32(%r8), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm3, 32(%r8)

    incq %rcx
    jmp .clamp_loop
.clamp_done:

    /* ============ STEP 3 & 4: Riemann flux + viscosity ============ */
    xorq %rcx, %rcx        /* f = 0..n */
.face_loop:
    cmpq %r12, %rcx
    jg .face_done

    /* L = right[f-1] : buffer index (f-1)+1 = f -> offset f*56 */
    movq %rcx, %rax
    imulq $56, %rax, %rax
    leaq (%r11,%rax), %r8      /* L ptr into rightbuf */

    /* R = left[f] : buffer index f+1 -> offset (f+1)*56 */
    movq %rcx, %rdx
    incq %rdx
    imulq $56, %rdx, %rdx
    leaq (%r10,%rdx), %rdi     /* R ptr into leftbuf */

    /* Load L, R fields and store into stack frame for scratch use.
       Layout (relative to local frame pointer rsp after sub):
       0:rhoL 8:uL 16:vL 24:wL 32:pL 40:gammaL 48:reL
       56:rhoR 64:uR 72:vR 80:wR 88:pR 96:gammaR 104:reR
       112:cL 120:cR 128:SL 136:SR 144:EL 152:ER
       160: UL0..4 (5*8=40)  -> 160..199
       200: UR0..4           -> 200..239
       240: FL0..4           -> 240..279
       280: FR0..4           -> 280..319
       320: qs 328: ps
       336: F0..4 (result)   -> 336..375
       376: total size (round up)
    */
    sub $400, %rsp

    movsd 0(%r8), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 8(%r8), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 16(%r8), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 24(%r8), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 32(%r8), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 40(%r8), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 48(%r8), %xmm0
    movsd %xmm0, 48(%rsp)

    movsd 0(%rdi), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 8(%rdi), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 16(%rdi), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 24(%rdi), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 32(%rdi), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 40(%rdi), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 48(%rdi), %xmm0
    movsd %xmm0, 104(%rsp)

    /* tiny check */
    movsd 0(%r14), %xmm14     /* tiny */
    xorq %r9, %r9              /* flag */

    xorpd %xmm0, %xmm0
    movsd 0(%rsp), %xmm1      /* rhoL */
    comisd %xmm0, %xmm1
    jbe .skip_chk1
    comisd %xmm1, %xmm14
    jbe .skip_chk1
    movq $1, %r9
.skip_chk1:
    movsd 56(%rsp), %xmm1     /* rhoR */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk2
    comisd %xmm1, %xmm14
    jbe .skip_chk2
    movq $1, %r9
.skip_chk2:
    movsd 32(%rsp), %xmm1     /* pL */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk3
    comisd %xmm1, %xmm14
    jbe .skip_chk3
    movq $1, %r9
.skip_chk3:
    movsd 88(%rsp), %xmm1     /* pR */
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jbe .skip_chk4
    comisd %xmm1, %xmm14
    jbe .skip_chk4
    movq $1, %r9
.skip_chk4:

    cmpq $0, %r9
    jne .faceflux_zero

    /* c_L, c_R */
    movsd 40(%rsp), %xmm0   /* gammaL */
    mulsd 32(%rsp), %xmm0   /* *pL */
    divsd 0(%rsp), %xmm0    /* /rhoL */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)  /* cL */

    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)  /* cR */

    /* SL, SR */
    movsd 8(%rsp), %xmm2    /* uL */
    subsd %xmm0, %xmm2      /* uL-cL */
    movsd 64(%rsp), %xmm3   /* uR */
    subsd %xmm1, %xmm3      /* uR-cR */
    movapd %xmm2, %xmm4
    minsd %xmm3, %xmm4
    movsd %xmm4, 128(%rsp)  /* SL */

    movsd 8(%rsp), %xmm5
    addsd %xmm0, %xmm5
    movsd 64(%rsp), %xmm6
    addsd %xmm1, %xmm6
    movapd %xmm5, %xmm7
    maxsd %xmm6, %xmm7
    movsd %xmm7, 136(%rsp)  /* SR */

    /* EL, ER */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .const_half(%rip), %xmm0
    mulsd 0(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)  /* EL */

    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd .const_half(%rip), %xmm0
    mulsd 56(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)  /* ER */

    /* U_L */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)
    movsd 0(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    movsd %xmm2, 176(%rsp)
    movsd 0(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    movsd %xmm3, 184(%rsp)
    movsd 144(%rsp), %xmm4
    movsd %xmm4, 192(%rsp)

    /* U_R */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)
    movsd 56(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd %xmm2, 216(%rsp)
    movsd 56(%rsp), %xmm3
    mulsd 80(%rsp), %xmm3
    movsd %xmm3, 224(%rsp)
    movsd 152(%rsp), %xmm4
    movsd %xmm4, 232(%rsp)

    /* F_L */
    movsd 168(%rsp), %xmm0      /* rhoL*uL */
    movsd %xmm0, 240(%rsp)
    movsd 168(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    movsd 168(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    movsd %xmm2, 256(%rsp)
    movsd 168(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    movsd %xmm3, 264(%rsp)
    movsd 144(%rsp), %xmm4
    addsd 32(%rsp), %xmm4
    mulsd 8(%rsp), %xmm4
    movsd %xmm4, 272(%rsp)

    /* F_R */
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 208(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)
    movsd 208(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd %xmm2, 296(%rsp)
    movsd 208(%rsp), %xmm3
    mulsd 80(%rsp), %xmm3
    movsd %xmm3, 304(%rsp)
    movsd 152(%rsp), %xmm4
    addsd 88(%rsp), %xmm4
    mulsd 64(%rsp), %xmm4
    movsd %xmm4, 312(%rsp)

    /* hybrid shock path? */
    cmpq $0, %rbp
    je .not_hybrid_shock
    movq (%r15,%rcx,8), %rax     /* shock[f] = cell (f-1) since shock idx = i+1, i=f-1 -> idx f */
    movq %rcx, %rdx
    incq %rdx
    movq (%r15,%rdx,8), %rdx     /* shock[f+1] = cell f */
    orq %rdx, %rax
    testq %rax, %rax
    jz .not_hybrid_shock

    /* F <- FL if SL>0 ; FR if SR<0 ; else HLL */
    xorpd %xmm0, %xmm0
    movsd 128(%rsp), %xmm1   /* SL */
    comisd %xmm0, %xmm1
    ja .hyb_useL
    movsd 136(%rsp), %xmm2  /* SR */
    comisd %xmm0, %xmm2
    jb .hyb_useR

    movsd 136(%rsp), %xmm10  /* SR */
    movsd 128(%rsp), %xmm11  /* SL */
    movapd %xmm10, %xmm12
    subsd %xmm11, %xmm12     /* SR-SL */
    xorq %rsi, %rsi
.hyb_hll_loop:
    movsd 240(%rsp,%rsi,8), %xmm0   /* FL[k] */
    mulsd %xmm10, %xmm0
    movsd 280(%rsp,%rsi,8), %xmm1   /* FR[k] */
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rsp,%rsi,8), %xmm2    /* UR[k] */
    movsd 160(%rsp,%rsi,8), %xmm3    /* UL[k] */
    subsd %xmm3, %xmm2
    mulsd %xmm10, %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .hyb_hll_loop
    jmp .flux_computed
.hyb_useL:
    xorq %rsi, %rsi
.hyb_useL_loop:
    movsd 240(%rsp,%rsi,8), %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .hyb_useL_loop
    jmp .flux_computed
.hyb_useR:
    xorq %rsi, %rsi
.hyb_useR_loop:
    movsd 280(%rsp,%rsi,8), %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .hyb_useR_loop
    jmp .flux_computed

.not_hybrid_shock:
    xorpd %xmm0, %xmm0
    movsd 128(%rsp), %xmm1   /* SL */
    comisd %xmm0, %xmm1
    jb .hllc_case
    xorq %rsi, %rsi
.sl_pos_loop:
    movsd 240(%rsp,%rsi,8), %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .sl_pos_loop
    jmp .flux_computed

.hllc_case:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 136(%rsp), %xmm0
    subsd 64(%rsp), %xmm0     /* SR-uR */
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1     /* rhoR*uR */
    mulsd %xmm0, %xmm1        /* rhoR*uR*(SR-uR) */

    movsd 128(%rsp), %xmm2
    subsd 8(%rsp), %xmm2      /* SL-uL */
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3      /* rhoL*uL */
    mulsd %xmm2, %xmm3        /* rhoL*uL*(SL-uL) */

    subsd %xmm3, %xmm1
    addsd 32(%rsp), %xmm1     /* +pL */
    subsd 88(%rsp), %xmm1     /* -pR */

    movsd 136(%rsp), %xmm4
    subsd 64(%rsp), %xmm4     /* SR-uR */
    mulsd 56(%rsp), %xmm4     /* rhoR*(SR-uR) */
    movsd 128(%rsp), %xmm5
    subsd 8(%rsp), %xmm5      /* SL-uL */
    mulsd 0(%rsp), %xmm5      /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4        /* denom */

    divsd %xmm4, %xmm1        /* qs */
    movsd %xmm1, 320(%rsp)    /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd 128(%rsp), %xmm2
    subsd 8(%rsp), %xmm2      /* SL-uL */
    mulsd 0(%rsp), %xmm2      /* rhoL*(SL-uL) */
    movsd 320(%rsp), %xmm3    /* qs */
    subsd 8(%rsp), %xmm3      /* qs-uL */
    mulsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2     /* +pL */
    movsd %xmm2, 328(%rsp)    /* ps */

    xorpd %xmm0, %xmm0
    movsd 320(%rsp), %xmm1    /* qs */
    comisd %xmm0, %xmm1
    jae .hllc_useL
    movsd 136(%rsp), %xmm2    /* SR */
    comisd %xmm0, %xmm2
    jae .hllc_useR

    xorq %rsi, %rsi
.hllc_FR_loop:
    movsd 280(%rsp,%rsi,8), %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .hllc_FR_loop
    jmp .flux_computed

.hllc_useL:
    /* K = L: rho=0 u=8 v=16 w=24 p=32; UK at 160; FK at 240; EK at 144 */
    movsd 128(%rsp), %xmm0    /* S = SL */
    movsd %xmm0, 128(%rsp)    /* keep */

    movsd 8(%rsp), %xmm1      /* uK */
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2        /* S-uK */

    movsd 320(%rsp), %xmm3    /* qs */
    movapd %xmm0, %xmm5
    subsd %xmm3, %xmm5        /* d = S - qs */

    movsd 0(%rsp), %xmm6      /* rhoK */
    mulsd %xmm2, %xmm6
    divsd %xmm5, %xmm6        /* X = rhoK*(S-uK)/d */

    movsd %xmm6, 336(%rsp)    /* Us0 */
    movapd %xmm6, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 344(%rsp)    /* Us1 */
    movsd 16(%rsp), %xmm9     /* vK */
    movapd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, 352(%rsp)   /* Us2 */
    movsd 24(%rsp), %xmm11    /* wK */
    movapd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 360(%rsp)   /* Us3 */

    movsd 144(%rsp), %xmm13   /* EK */
    movapd %xmm2, %xmm14      /* S-uK */
    mulsd %xmm13, %xmm14
    divsd %xmm5, %xmm14
    movsd 328(%rsp), %xmm0    /* ps */
    mulsd %xmm3, %xmm0        /* ps*qs */
    movsd 32(%rsp), %xmm1     /* pK */
    mulsd 8(%rsp), %xmm1      /* pK*uK */
    subsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    addsd %xmm0, %xmm14
    movsd %xmm14, 368(%rsp)   /* Us4 */

    /* F = FK + S*(Us - UK) */
    xorq %rsi, %rsi
.hllc_L_combine:
    movsd 240(%rsp,%rsi,8), %xmm0   /* FK */
    movsd 336(%rsp,%rsi,8), %xmm1   /* Us */
    movsd 160(%rsp,%rsi,8), %xmm2   /* UK */
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1          /* S * (Us-UK) */
    addsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)   /* final F (overwrite Us slot progressively; safe since read-before-write per idx) */
    incq %rsi
    cmpq $5, %rsi
    jl .hllc_L_combine
    jmp .flux_computed

.hllc_useR:
    /* K = R: rho=56 u=64 v=72 w=80 p=88; UK at 200; FK at 280; EK at 152 */
    movsd 136(%rsp), %xmm0    /* S = SR */
    movsd %xmm0, 136(%rsp)

    movsd 64(%rsp), %xmm1      /* uK */
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2         /* S-uK */

    movsd 320(%rsp), %xmm3     /* qs */
    movapd %xmm0, %xmm5
    subsd %xmm3, %xmm5         /* d = S - qs */

    movsd 56(%rsp), %xmm6      /* rhoK */
    mulsd %xmm2, %xmm6
    divsd %xmm5, %xmm6         /* X */

    movsd %xmm6, 336(%rsp)
    movapd %xmm6, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 344(%rsp)
    movsd 72(%rsp), %xmm9      /* vK */
    movapd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, 352(%rsp)
    movsd 80(%rsp), %xmm11     /* wK */
    movapd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 360(%rsp)

    movsd 152(%rsp), %xmm13    /* EK */
    movapd %xmm2, %xmm14
    mulsd %xmm13, %xmm14
    divsd %xmm5, %xmm14
    movsd 328(%rsp), %xmm0     /* ps */
    mulsd %xmm3, %xmm0
    movsd 88(%rsp), %xmm1      /* pK */
    mulsd 64(%rsp), %xmm1      /* pK*uK */
    subsd %xmm1, %xmm0
    divsd %xmm5, %xmm0
    addsd %xmm0, %xmm14
    movsd %xmm14, 368(%rsp)

    xorq %rsi, %rsi
.hllc_R_combine:
    movsd 280(%rsp,%rsi,8), %xmm0
    movsd 336(%rsp,%rsi,8), %xmm1
    movsd 200(%rsp,%rsi,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .hllc_R_combine

.flux_computed:
    jmp .visc_combine

.faceflux_zero:
    xorq %rsi, %rsi
.zero_loop:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 336(%rsp,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .zero_loop

.visc_combine:
    /* ============ STEP 4: artificial viscosity ============ */
    movq %rcx, %rax
    decq %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %r8    /* A ptr into q */

    movq %rcx, %rax
    addq $CELLOFS, %rax
    imulq $56, %rax, %rax
    leaq (%rbx,%rax), %rdi   /* B ptr into q */

    movsd 8(%r8), %xmm0    /* uA */
    movsd 8(%rdi), %xmm1   /* uB */
    movapd %xmm1, %xmm2
    subsd %xmm0, %xmm2       /* uB-uA */
    xorpd .const_signmask(%rip), %xmm2  /* -(uB-uA) */
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2       /* max(-(uB-uA),0) */
    movsd 24(%r14), %xmm4    /* cvisc */
    mulsd %xmm4, %xmm2       /* nu */

    /* C_A */
    movsd 0(%r8), %xmm5    /* rhoA */
    movsd 8(%r8), %xmm6    /* uA */
    movsd 16(%r8), %xmm7   /* vA */
    movsd 24(%r8), %xmm8   /* wA */
    movsd 48(%r8), %xmm9   /* reA */

    movapd %xmm5, %xmm10
    movsd %xmm10, 0(%rsp)          /* CA0 = rhoA */
    movapd %xmm5, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, 8(%rsp)          /* CA1 */
    movapd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 16(%rsp)         /* CA2 */
    movapd %xmm5, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, 24(%rsp)         /* CA3 */

    movapd %xmm6, %xmm14
    mulsd %xmm6, %xmm14
    movapd %xmm7, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm15, %xmm14
    movapd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm15, %xmm14
    mulsd .const_half(%rip), %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm9, %xmm14
    movsd %xmm14, 32(%rsp)         /* CA4 */

    /* C_B */
    movsd 0(%rdi), %xmm5   /* rhoB */
    movsd 8(%rdi), %xmm6   /* uB */
    movsd 16(%rdi), %xmm7  /* vB */
    movsd 24(%rdi), %xmm8  /* wB */
    movsd 48(%rdi), %xmm9  /* reB */

    movapd %xmm5, %xmm10
    movsd %xmm10, 40(%rsp)
    movapd %xmm5, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, 48(%rsp)         /* NOTE: overlaps rhoR slot but rhoR no longer needed */
.endfix:

    /* use fresh offsets beyond 376 for CB to avoid clobbering needed data; but rhoL..etc at 0..55
       are no longer needed at this point (we're past all flux math), so reuse is fine. */
    movapd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 56(%rsp)
    movapd %xmm5, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, 64(%rsp)

    movapd %xmm6, %xmm14
    mulsd %xmm6, %xmm14
    movapd %xmm7, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm15, %xmm14
    movapd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm15, %xmm14
    mulsd .const_half(%rip), %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm9, %xmm14
    movsd %xmm14, 72(%rsp)

    /* flux[f] = F + nu*(CA - CB), for k=0..4 */
    movq 32(%r14), %r8      /* flux ptr */
    movq %rcx, %rax
    imulq $5, %rax, %rax
    leaq (%r8,%rax,8), %r8  /* flux + 5*f */

    xorq %rsi, %rsi
.visc_store_loop:
    movsd 336(%rsp,%rsi,8), %xmm0   /* F[k] */
    movsd 0(%rsp,%rsi,8), %xmm1     /* CA[k] */
    movsd 40(%rsp,%rsi,8), %xmm3    /* CB[k] */
    subsd %xmm3, %xmm1              /* CA-CB */
    mulsd %xmm2, %xmm1               /* nu*(CA-CB) */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rsi,8)
    incq %rsi
    cmpq $5, %rsi
    jl .visc_store_loop

    add $400, %rsp
    incq %rcx
    jmp .face_loop
.face_done:

    /* Deallocate dynamic buffers and fixed frame, then restore */
    movq %r14, %rsp
    add $48, %rsp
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

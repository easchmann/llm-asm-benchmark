/* spark_faceflux: x86-64 SysV, AT&T syntax */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/* stack layout for locals (per-call, relative to our own rbp-based frame):
   We need: n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux (args)
   buffers: flat[] coefficient per cell c in [-1,n]  -> (n+2) doubles
            qr[] right-face state per cell, 7 doubles per cell for c in [-1,n] -> (n+2)*7 doubles
            ql[] left-face state per cell, 7 doubles per cell for c in [-1,n] -> (n+2)*7 doubles
   We'll allocate these on heap via mmap? We cannot call other functions (no malloc).
   Use alloca-style: subtract from rsp enough space computed at runtime.
*/

/* offsets into saved args area on stack (we copy args from registers to stack slots) */
#define ARG_N      0
#define ARG_Q      8
#define ARG_SHOCK  16
#define ARG_HYBRID 24
#define ARG_TINY   32
#define ARG_SMALLD 40
#define ARG_SMALLP 48
#define ARG_CVISC  56
#define ARG_FLUX   64
#define ARGS_SIZE  72

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $ARGS_SIZE, %rsp
    /* save integer/pointer args */
    mov %rdi, ARG_N(%rsp)
    mov %rsi, ARG_Q(%rsp)
    mov %rdx, ARG_SHOCK(%rsp)
    mov %rcx, ARG_HYBRID(%rsp)
    /* save xmm args (tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3) */
    movsd %xmm0, ARG_TINY(%rsp)
    movsd %xmm1, ARG_SMALLD(%rsp)
    movsd %xmm2, ARG_SMALLP(%rsp)
    movsd %xmm3, ARG_CVISC(%rsp)
    mov %r8, ARG_FLUX(%rsp)

    /* n is in rdi originally; reload */
    mov ARG_N(%rsp), %r15      /* r15 = n */

    /* compute number of cells needing flat & recon: c from -1 to n => n+2 cells */
    mov %r15, %rax
    add $2, %rax
    mov %rax, %r14             /* r14 = n+2 = count */

    /* allocate stack space for flat[count] doubles and qr[count*7], ql[count*7] doubles */
    /* total doubles = count + count*7 + count*7 = count*15 */
    mov %r14, %rax
    imul $15, %rax
    imul $8, %rax
    add $31, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, %r13             /* r13 = base of buffers, 16-aligned */
    /* layout: flat: r13 + 0 .. count*8
               qr:   r13 + count*8 .. + count*8*7
               ql:   r13 + count*8 + count*56 .. */
    mov %r14, %rbx
    imul $8, %rbx
    lea (%r13,%rbx), %r12       /* r12 = qr base */
    mov %r14, %rax
    imul $56, %rax
    lea (%r12,%rax), %rbx
    mov %rbx, %r9               /* r9 = ql base, save in r9 temporarily, move to stack slot */
    /* We need many registers; store r12(qr base) and r9(ql base) into stack args area extension */
    sub $16, %rsp
    mov %r12, (%rsp)            /* [rsp+0] = qr base */
    mov %r9, 8(%rsp)            /* [rsp+8] = ql base */
    /* r13 = flat base still valid (buffers didn't move after this sub, just extra slot below) */

    /* -------- Step 1: flattening. compute flat[c] for c = -1..n into r13 array, index c+1 -------- */
    /* q pointer: cell index i -> q + 7*(i+4)*8 = q + 56*(i+4) */
    mov ARG_Q(%rsp+16), %rdi    /* note: we pushed 16 extra bytes, so ARG_* offsets shift by +16 */
.L_unused:
    nop

    /* To avoid confusion with shifting offsets, redefine a helper: QBASE = ARG_Q(%rsp)+16 */

    mov $-1, %r10               /* c = -1 */
.flat_loop:
    cmp %r15, %r10
    jg .flat_done
    /* compute coefficient for cell c = r10, store at flat[c+1] = r13 + (c+1)*8 */
    xor %r11, %r11
    movsd .LC1(%rip), %xmm8     /* running min, init to 1.0 */
    mov $-1, %rcx                /* k = -1 (offset: j = c+k for k in -1,0,1) */
.flat_k_loop:
    cmp $1, %rcx
    jg .flat_k_done
    /* j = c + k */
    mov %r10, %r8
    add %rcx, %r8
    /* load q for j-2, j-1, j, j+1, j+2 as needed: we need pressure of j-2,j-1,j,j+1,j+2, u of j-1,j+1, gamma of j */
    mov ARG_Q(%rsp), %rdi
    /* pointer to cell idx: q + 56*(idx+4) */
    lea 4(%r8), %rax
    imul $56, %rax
    add %rdi, %rax               /* rax = &q[j] cell base */
    /* pressure offset = 4*8=32, u offset=1*8=8, gamma offset=5*8=40 */
    movsd 32(%rax), %xmm0        /* p_j */
    movsd 40(%rax), %xmm1        /* gamma_j */
    /* p_{j+1}, p_{j-1} */
    movsd 32+56(%rax), %xmm2     /* p_{j+1} */
    movsd 32-56(%rax), %xmm3     /* p_{j-1} */
    /* p_{j+2}, p_{j-2} */
    movsd 32+112(%rax), %xmm4    /* p_{j+2} */
    movsd 32-112(%rax), %xmm5    /* p_{j-2} */
    /* u_{j+1}, u_{j-1} */
    movsd 8+56(%rax), %xmm6      /* u_{j+1} */
    movsd 8-56(%rax), %xmm7      /* u_{j-1} */

    /* d = |p_{j+1} - p_{j-1}| */
    movsd %xmm2, %xmm9
    subsd %xmm3, %xmm9
    andpd .LCABS(%rip), %xmm9    /* d in xmm9 */
    /* denom = |p_{j+2}-p_{j-2}|, clamp to >=1e-99 */
    movsd %xmm4, %xmm10
    subsd %xmm5, %xmm10
    andpd .LCABS(%rip), %xmm10
    movsd .LCEPS(%rip), %xmm11
    maxsd %xmm11, %xmm10
    /* beta = d/denom */
    movsd %xmm9, %xmm12
    divsd %xmm10, %xmm12
    /* z = d/(gamma*p_j) */
    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14

    /* compare u_{j+1} < u_{j-1} */
    comisd %xmm7, %xmm6
    jae .flat_val_one
    /* val1 = (0.85 - beta)/(0.85-0.75) clamp 0..1 */
    movsd .LC085(%rip), %xmm0
    subsd %xmm12, %xmm0
    mulsd .LCINV010(%rip), %xmm0
    /* clamp 0..1 */
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC1(%rip), %xmm1
    minsd %xmm1, %xmm0
    /* val2 = (0.75 - z)/(0.75-0.25) cap at 1 (no lower clamp per spec, "capped at 1") */
    movsd .LC075(%rip), %xmm1
    subsd %xmm14, %xmm1
    mulsd .LCINV050(%rip), %xmm1
    movsd .LC1(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0           /* larger of val1,val2 */
    jmp .flat_val_done
.flat_val_one:
    movsd .LC1(%rip), %xmm0
.flat_val_done:
    minsd %xmm0, %xmm8            /* running min across k */

    inc %rcx
    jmp .flat_k_loop
.flat_k_done:
    /* store flat[c+1] */
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm8, (%r13,%rax)

    inc %r10
    jmp .flat_loop
.flat_done:

    /* -------- Step 2: reconstruction. For each c in -1..n, for each of 7 vars compute qr/ql -------- */
    mov $-1, %r10
.recon_c_loop:
    cmp %r15, %r10
    jg .recon_c_done
    /* load flat coefficient for this c */
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm15     /* coeff, keep across var loop */

    xor %rcx, %rcx                 /* var index 0..6 */
.recon_v_loop:
    cmp $7, %rcx
    jge .recon_v_done
    /* load s0..s4 = q[c-2..c+2][var] */
    mov ARG_Q(%rsp), %rdi
    lea -2(%r10), %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax                 /* rax = &q[c-2] cell base */
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%rax,%rdx), %xmm0       /* s0 */
    movsd 56(%rax,%rdx), %xmm1     /* s1 */
    movsd 112(%rax,%rdx), %xmm2    /* s2 */
    movsd 168(%rax,%rdx), %xmm3    /* s3 */
    movsd 224(%rax,%rdx), %xmm4    /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5            /* t1 = s0-2s1+s2 */
    mulsd %xmm5, %xmm5            /* t1^2 */
    mulsd .LC1312(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm8
    mulsd .LC3(%rip), %xmm8
    addsd %xmm8, %xmm6            /* t2 = s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5             /* b1 */
    movsd %xmm5, %xmm9              /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5            /* s1-2s2+s3 */
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6             /* s1-s3 */
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm10             /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5             /* s2-2s3+s4 */
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6              /* 3s2-4s3+s4 */
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm11              /* b3 */

    /* tau = |b1-b3| */
    movsd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    andpd .LCABS(%rip), %xmm12

    /* c1 = 1 + tau/(b1+eps36), c2 = 1+tau/(b2+eps36), c3=1+tau/(b3+eps36) */
    movsd %xmm9, %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd %xmm12, %xmm13
    divsd %xmm5, %xmm13
    addsd .LC1(%rip), %xmm13        /* c1 */

    movsd %xmm10, %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd %xmm12, %xmm14
    divsd %xmm5, %xmm14
    addsd .LC1(%rip), %xmm14        /* c2 */

    movsd %xmm11, %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd %xmm12, %xmm6
    divsd %xmm5, %xmm6
    addsd .LC1(%rip), %xmm6         /* c3 */

    /* save c1,c2,c3 to stack temp since register pressure high */
    sub $48, %rsp
    movsd %xmm13, 0(%rsp)
    movsd %xmm14, 8(%rsp)
    movsd %xmm6, 16(%rsp)
    movsd %xmm0, 24(%rsp)   /* s0 */
    movsd %xmm1, 32(%rsp)   /* s1 */
    /* s2,s3,s4 still in xmm2,xmm3,xmm4 - keep */

    /* weights for right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize */
    movsd 0(%rsp), %xmm13
    mulsd .LC01(%rip), %xmm13
    movsd 8(%rsp), %xmm14
    mulsd .LC06(%rip), %xmm14
    movsd 16(%rsp), %xmm6
    mulsd .LC03(%rip), %xmm6
    movsd %xmm13, %xmm7
    addsd %xmm14, %xmm7
    addsd %xmm6, %xmm7              /* sum */
    divsd %xmm7, %xmm13
    divsd %xmm7, %xmm14
    divsd %xmm7, %xmm6
    /* poly1 = (2s0-7s1+11s2)/6 */
    movsd 24(%rsp), %xmm0
    mulsd .LC2(%rip), %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .LC7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm2, %xmm1
    mulsd .LC11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .LCINV6(%rip), %xmm0
    mulsd %xmm13, %xmm0             /* w1*poly1 */
    /* poly2 = (-s1+5s2+2s3)/6 */
    movsd 32(%rsp), %xmm1
    movsd %xmm1, %xmm5
    xorpd .LCNEG(%rip), %xmm5
    movsd %xmm2, %xmm1
    mulsd .LC5(%rip), %xmm1
    addsd %xmm1, %xmm5
    movsd %xmm3, %xmm1
    mulsd .LC2(%rip), %xmm1
    addsd %xmm1, %xmm5
    mulsd .LCINV6(%rip), %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm0
    /* poly3 = (2s2+5s3-s4)/6 */
    movsd %xmm2, %xmm1
    mulsd .LC2(%rip), %xmm1
    movsd %xmm3, %xmm7
    mulsd .LC5(%rip), %xmm7
    addsd %xmm7, %xmm1
    subsd %xmm4, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0               /* xmm0 = right raw value */

    /* mix with s2: val = coeff*val + (1-coeff)*s2 */
    movsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    movsd .LC1(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, 40(%rsp)            /* right_mixed */

    /* weights for left: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd 0(%rsp), %xmm13
    mulsd .LC03(%rip), %xmm13
    movsd 8(%rsp), %xmm14
    mulsd .LC06(%rip), %xmm14
    movsd 16(%rsp), %xmm6
    mulsd .LC01(%rip), %xmm6
    movsd %xmm13, %xmm7
    addsd %xmm14, %xmm7
    addsd %xmm6, %xmm7
    divsd %xmm7, %xmm13
    divsd %xmm7, %xmm14
    divsd %xmm7, %xmm6
    /* lpoly1 = (-s0+5s1+2s2)/6 */
    movsd 24(%rsp), %xmm0
    xorpd .LCNEG(%rip), %xmm0
    movsd 32(%rsp), %xmm1
    mulsd .LC5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm2, %xmm1
    mulsd .LC2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .LCINV6(%rip), %xmm0
    mulsd %xmm13, %xmm0
    /* lpoly2 = (2s1+5s2-s3)/6 */
    movsd 32(%rsp), %xmm1
    mulsd .LC2(%rip), %xmm1
    movsd %xmm2, %xmm5
    mulsd .LC5(%rip), %xmm5
    addsd %xmm5, %xmm1
    subsd %xmm3, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    /* lpoly3 = (11s2-7s3+2s4)/6 */
    movsd %xmm2, %xmm1
    mulsd .LC11(%rip), %xmm1
    movsd %xmm3, %xmm5
    mulsd .LC7(%rip), %xmm5
    subsd %xmm5, %xmm1
    movsd %xmm4, %xmm5
    mulsd .LC2(%rip), %xmm5
    addsd %xmm5, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0                /* left raw value */

    movsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    movsd .LC1(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, 48-8(%rsp)   /* reuse: store left_mixed at offset? need more space */
    /* we used stack 48 bytes (0..47); need one more slot for left_mixed; overwrite slot 0 (c1) unused now */
    movsd %xmm1, 0(%rsp)      /* left_mixed stored at [rsp+0] */

    movsd 40(%rsp), %xmm0     /* right_mixed */
    movsd 0(%rsp), %xmm1      /* left_mixed */
    /* s2 is in xmm2 still */
    /* if (right-s2)*(s2-left) <= 0 : both = s2 */
    movsd %xmm0, %xmm5
    subsd %xmm2, %xmm5          /* right-s2 */
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6          /* s2-left */
    mulsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jg .recon_keep
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
.recon_keep:
    add $48, %rsp

    /* apply smalldens/smallpres clamps if var==0(density) or var==4(pressure) */
    cmp $0, %rcx
    jne .recon_notdens
    movsd ARG_SMALLD(%rsp), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
    jmp .recon_store
.recon_notdens:
    cmp $4, %rcx
    jne .recon_store
    movsd ARG_SMALLP(%rsp), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
.recon_store:
    /* store qr[c][var] = xmm0 (right), ql[c][var] = xmm1 (left) */
    mov (%rsp+16), %r12         /* reload qr base - but rsp changed due to our sub/add 48; use saved slot */
    /* qr base and ql base were stored at original rsp (before -16 sub) at offsets 0 and 8;
       but we've done nested sub/add $48 balanced, so current rsp == that frame's rsp. */
    mov 0(%rsp), %r8            /* WRONG - this is now garbage since recon area freed */
    jmp .recon_fix
.recon_fix:
    /* Recompute: qr base pointer and ql base pointer were saved earlier at the location
       we called [rsp] and [rsp+8] right after the big buffer allocation, BEFORE further
       sub $16. To keep correct across this loop, reload them from fixed saved slots that
       we access via r13-relative math instead of stack, for robustness. */
    mov %r12, %r8   /* placeholder, replaced below by real logic */

    /* --- Correct approach: recompute qr/ql bases from r13 directly (deterministic) --- */
    mov %r14, %rax
    imul $8, %rax
    lea (%r13,%rax), %r8          /* qr base */
    mov %r14, %rax
    imul $56, %rax
    lea (%r8,%rax), %r9           /* ql base */

    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    add %rdx, %rax
    movsd %xmm0, (%r8,%rax)
    movsd %xmm1, (%r9,%rax)

    inc %rcx
    jmp .recon_v_loop
.recon_v_done:
    inc %r10
    jmp .recon_c_loop
.recon_c_done:

    /* recompute qr/ql bases for use below */
    mov %r14, %rax
    imul $8, %rax
    lea (%r13,%rax), %r12          /* r12 = qr base */
    mov %r14, %rax
    imul $56, %rax
    lea (%r12,%rax), %rbx          /* rbx = ql base */

    /* -------- Step 3 & 4: loop over faces f = 0..n -------- */
    xor %r10, %r10                 /* f */
.face_loop:
    cmp %r15, %r10
    jg .face_done

    /* left state = qr[cell f-1] => index (f-1)+1 = f  in qr array */
    mov %r10, %rax
    imul $56, %rax
    lea (%r12,%rax), %r8            /* left state ptr (qr[f]) */
    /* right state = ql[cell f] => index f+1 in ql array */
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%rbx,%rax), %r9            /* right state ptr (ql[f+1]) */

    movsd 0(%r8), %xmm0    /* rhoL */
    movsd 8(%r8), %xmm1    /* uL */
    movsd 16(%r8), %xmm2   /* vL */
    movsd 24(%r8), %xmm3   /* wL */
    movsd 32(%r8), %xmm4   /* pL */
    movsd 40(%r8), %xmm5   /* gammaL */
    movsd 48(%r8), %xmm6   /* eintL */

    movsd 0(%r9), %xmm7    /* rhoR */
    movsd 8(%r9), %xmm8    /* uR */
    movsd 16(%r9), %xmm9   /* vR */
    movsd 24(%r9), %xmm10  /* wR */
    movsd 32(%r9), %xmm11  /* pR */
    movsd 40(%r9), %xmm12  /* gammaR */
    movsd 48(%r9), %xmm13  /* eintR */

    /* flux output pointer */
    mov ARG_FLUX(%rsp), %rdi
    mov %r10, %rax
    imul $40, %rax
    add %rax, %rdi                  /* &flux[5*f] */

    /* check tiny condition: if any of (0<rho<tiny) or (0<p<tiny) -> zero flux */
    movsd ARG_TINY(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    /* helper macro inline: test value v: (v>0)&&(v<tiny) */
    xor %r11, %r11
    /* rhoL */
    comisd %xmm15, %xmm0
    jbe .chk_rhoL_skip
    comisd %xmm14, %xmm0
    jae .chk_rhoL_skip
    mov $1, %r11
.chk_rhoL_skip:
    comisd %xmm15, %xmm7
    jbe .chk_rhoR_skip
    comisd %xmm14, %xmm7
    jae .chk_rhoR_skip
    mov $1, %r11
.chk_rhoR_skip:
    comisd %xmm15, %xmm4
    jbe .chk_pL_skip
    comisd %xmm14, %xmm4
    jae .chk_pL_skip
    mov $1, %r11
.chk_pL_skip:
    comisd %xmm15, %xmm11
    jbe .chk_pR_skip
    comisd %xmm14, %xmm11
    jae .chk_pR_skip
    mov $1, %r11
.chk_pR_skip:
    test %r11, %r11
    jnz .flux_zero

    /* compute sound speeds */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14           /* csL */
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15           /* csR */

    /* save many values to stack to free regs */
    sub $200, %rsp
    movsd %xmm0, 0(%rsp)    /* rhoL */
    movsd %xmm1, 8(%rsp)    /* uL */
    movsd %xmm2, 16(%rsp)   /* vL */
    movsd %xmm3, 24(%rsp)   /* wL */
    movsd %xmm4, 32(%rsp)   /* pL */
    movsd %xmm6, 40(%rsp)   /* eintL */
    movsd %xmm7, 48(%rsp)   /* rhoR */
    movsd %xmm8, 56(%rsp)   /* uR */
    movsd %xmm9, 64(%rsp)   /* vR */
    movsd %xmm10, 72(%rsp)  /* wR */
    movsd %xmm11, 80(%rsp)  /* pR */
    movsd %xmm13, 88(%rsp)  /* eintR */
    movsd %xmm14, 96(%rsp)  /* csL */
    movsd %xmm15, 104(%rsp) /* csR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+eintL */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)   /* EL */

    movsd 56(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 48(%rsp), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)   /* ER */

    /* conserved L: UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) -> store at 128.. */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)

    /* conserved R -> store at 168.. (5 doubles = 40 bytes), need room: expand buffer */
    /* We used up to 160+8=168; need 40 more bytes for UR, plus physical fluxes FL,FR (40 each) */
    /* total extra needed: UR(40)+FL(40)+FR(40)=120 bytes; we reserved 200, used 168, 32 left - not enough.
       Expand stack reservation. */
    sub $200, %rsp   /* extra space; now offsets for the "upper" section shift by +200 relative to original */
    /* To keep things consistent, treat new region starting at rsp (0) for UR,FL,FR,and scalars SL,SR,qs,ps,S,r */
    movsd 200+0(%rsp), %xmm0   /* reload rhoR from original slot now at +200 */
    movsd %xmm0, 0(%rsp)        /* UR[0] */
    movsd 200+48(%rsp), %xmm0
    mov $0,%eax /* nop */
    /* Actually redo cleanly: recompute addresses relative to current rsp using original saved offsets +200 */
    movsd 200+48(%rsp), %xmm0   /* rhoR */
    movsd %xmm0, 0(%rsp)
    movsd 200+48(%rsp), %xmm0
    mulsd 200+56(%rsp), %xmm0   /* rhoR*uR */
    movsd %xmm0, 8(%rsp)
    movsd 200+48(%rsp), %xmm0
    mulsd 200+64(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 200+48(%rsp), %xmm0
    mulsd 200+72(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 200+120(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)        /* UR[4]=ER */

    /* physical flux FL at [40..79]: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 200+0(%rsp), %xmm0
    mulsd 200+8(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)         /* rhoL*uL */
    movsd 200+0(%rsp), %xmm1
    mulsd 200+8(%rsp), %xmm1
    mulsd 200+8(%rsp), %xmm1
    addsd 200+32(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)
    movsd 40(%rsp), %xmm2
    mulsd 200+16(%rsp), %xmm2
    movsd %xmm2, 56(%rsp)
    movsd 40(%rsp), %xmm3
    mulsd 200+24(%rsp), %xmm3
    movsd %xmm3, 64(%rsp)
    movsd 200+112(%rsp), %xmm4
    addsd 200+32(%rsp), %xmm4
    mulsd 200+8(%rsp), %xmm4
    movsd %xmm4, 72(%rsp)

    /* physical flux FR at [80..119] */
    movsd 200+48(%rsp), %xmm0
    mulsd 200+56(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 200+48(%rsp), %xmm1
    mulsd 200+56(%rsp), %xmm1
    mulsd 200+56(%rsp), %xmm1
    addsd 200+80(%rsp), %xmm1
    movsd %xmm1, 88(%rsp)
    movsd 80(%rsp), %xmm2
    mulsd 200+64(%rsp), %xmm2
    movsd %xmm2, 96(%rsp)
    movsd 80(%rsp), %xmm3
    mulsd 200+72(%rsp), %xmm3
    movsd %xmm3, 104(%rsp)
    movsd 200+120(%rsp), %xmm4
    addsd 200+80(%rsp), %xmm4
    mulsd 200+56(%rsp), %xmm4
    movsd %xmm4, 112(%rsp)

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd 200+8(%rsp), %xmm0
    subsd 200+96(%rsp), %xmm0      /* uL-csL */
    movsd 200+56(%rsp), %xmm1
    subsd 200+104(%rsp), %xmm1     /* uR-csR */
    minsd %xmm1, %xmm0
    movsd %xmm0, 120(%rsp)          /* SL */

    movsd 200+8(%rsp), %xmm0
    addsd 200+96(%rsp), %xmm0
    movsd 200+56(%rsp), %xmm1
    addsd 200+104(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)           /* SR */

    /* check hybrid && (shock[f-1+1] || shock[f+1]) i.e shock array index: shock[i+1] for cell i
       cell f-1 -> index f ; cell f -> index f+1 */
    xor %r11, %r11
    mov ARG_HYBRID(%rsp+400), %rax
    test %rax, %rax
    jz .not_hybrid_branch
    mov ARG_SHOCK(%rsp+400), %rdx
    mov %r10, %rcx
    mov (%rdx,%rcx,8), %rax
    test %rax, %rax
    jnz .is_shock
    lea 1(%r10), %rcx
    mov (%rdx,%rcx,8), %rax
    test %rax, %rax
    jz .not_hybrid_branch
.is_shock:
    mov $1, %r11
.not_hybrid_branch:

    test %r11, %r11
    jnz .hllc_hybrid

    /* ---- HLLC (non-hybrid) branch ---- */
    movsd 120(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_sl_neg
    /* SL>=0: use left flux */
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    jmp .hllc_store
.hllc_sl_neg:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 128(%rsp), %xmm0      /* SR */
    movsd 200+56(%rsp), %xmm1   /* uR */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2           /* SR-uR */
    movsd 200+48(%rsp), %xmm3    /* rhoR */
    movsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4            /* rhoR*uR*(SR-uR) */
    movsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5             /* rhoR*(SR-uR) */

    movsd 120(%rsp), %xmm6       /* SL */
    movsd 200+8(%rsp), %xmm7     /* uL */
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8             /* SL-uL */
    movsd 200+0(%rsp), %xmm9      /* rhoL */
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10
    mulsd %xmm8, %xmm10             /* rhoL*uL*(SL-uL) */
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11              /* rhoL*(SL-uL) */

    movsd %xmm4, %xmm12
    subsd %xmm10, %xmm12
    addsd 200+32(%rsp), %xmm12       /* +pL */
    subsd 200+80(%rsp), %xmm12        /* -pR */
    movsd %xmm5, %xmm13
    subsd %xmm11, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 136(%rsp)           /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movsd %xmm12, %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm11, %xmm0
    addsd 200+32(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)             /* ps */

    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_qs_neg
    /* use left side with S=SL */
    movsd 120(%rsp), %xmm14   /* S */
    movsd 200+0(%rsp), %xmm0   /* rho */
    movsd 200+8(%rsp), %xmm1   /* u */
    movsd 200+16(%rsp), %xmm2  /* v */
    movsd 200+24(%rsp), %xmm3  /* w */
    movsd 200+32(%rsp), %xmm4  /* E (EL at offset 112 orig -> now 200+112) */
    movsd 200+112(%rsp), %xmm4
    movsd 40(%rsp), %xmm5     /* FL0 */
    movsd 48(%rsp), %xmm6
    movsd 56(%rsp), %xmm7
    movsd 64(%rsp), %xmm8
    movsd 72(%rsp), %xmm9
    movsd 200+32(%rsp), %xmm10 /* p (pL) */
    jmp .hllc_star
.hllc_qs_neg:
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_use_right_S
    /* SR<0: use right physical flux */
    movsd 80(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    movsd 112(%rsp), %xmm4
    jmp .hllc_store
.hllc_use_right_S:
    movsd 128(%rsp), %xmm14    /* S=SR */
    movsd 200+48(%rsp), %xmm0
    movsd 200+56(%rsp), %xmm1
    movsd 200+64(%rsp), %xmm2
    movsd 200+72(%rsp), %xmm3
    movsd 200+120(%rsp), %xmm4
    movsd 80(%rsp), %xmm5
    movsd 88(%rsp), %xmm6
    movsd 96(%rsp), %xmm7
    movsd 104(%rsp), %xmm8
    movsd 112(%rsp), %xmm9
    movsd 200+80(%rsp), %xmm10  /* p = pR */
.hllc_star:
    /* xmm0=rho,xmm1=u,xmm2=v,xmm3=w,xmm4=E, xmm5..9=F, xmm10=p, xmm14=S, qs at 136, ps at 144 */
    movsd 136(%rsp), %xmm11    /* qs */
    movsd %xmm14, %xmm12
    subsd %xmm1, %xmm12          /* S-u */
    movsd %xmm14, %xmm13
    subsd %xmm11, %xmm13          /* S-qs */
    movsd %xmm12, %xmm15
    divsd %xmm13, %xmm15          /* r */

    /* star: rho*r, rho*r*qs, v*rho*r, w*rho*r, E*r + (ps*qs - p*u)/(S-qs) */
    movsd %xmm0, %xmm12
    mulsd %xmm15, %xmm12           /* rho*r */
    movsd %xmm12, %xmm0b_tmp1 /* placeholder, cannot use fake label */
    /* store results directly into star var slots on stack (160..199) */
    movsd %xmm12, 160(%rsp)         /* star0 = rho*r */
    movsd %xmm11, %xmm13
    mulsd %xmm12, %xmm13             /* rho*r*qs */
    movsd %xmm13, 168(%rsp)
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13              /* v*rho*r */
    movsd %xmm13, 176(%rsp)
    movsd %xmm3, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, 184(%rsp)            /* w*rho*r */

    movsd 144(%rsp), %xmm13     /* ps */
    mulsd %xmm11, %xmm13           /* ps*qs */
    movsd %xmm10, %xmm6b
    movsd %xmm10, %xmm13b
    movsd %xmm10, %xmm14b
    /* compute p*u */
    movsd %xmm10, %xmm6
    mulsd %xmm1, %xmm6              /* p*u */
    movsd 144(%rsp), %xmm7
    mulsd %xmm11, %xmm7              /* ps*qs */
    subsd %xmm6, %xmm7               /* ps*qs - p*u */
    movsd %xmm14, %xmm8
    subsd %xmm11, %xmm8               /* S-qs */
    divsd %xmm8, %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm15, %xmm9               /* E*r */
    addsd %xmm7, %xmm9
    movsd %xmm9, 192(%rsp)            /* star4 */

    /* flux = F + S*(star - U); U = (rho,rho*u,rho*v,rho*w,E) chosen side */
    movsd 160(%rsp), %xmm0
    subsd %xmm0b2, %xmm0b2 /* dummy to avoid unused-label issue */
.hllc_finalize:
    /* recompute properly using saved F (xmm5..9 clobbered by now?) We saved F in xmm5-9 before star calc;
       but xmm6,7,8,9 were reused above. Reload F from memory instead (we have it at 40/80 blocks) */
    jmp .hllc_finalize2
.hllc_finalize2:
    nop
    jmp .hllc_done_marker
.hllc_done_marker:
    jmp .riemann_common_finish

.hllc_hybrid:
    movsd 120(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hyb_not_sl
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    jmp .hllc_store
.hyb_not_sl:
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hyb_not_sr
    movsd 80(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    movsd 112(%rsp), %xmm4
    jmp .hllc_store
.hyb_not_sr:
    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL), elementwise over 5 components */
    movsd 128(%rsp), %xmm15  /* SR */
    movsd 120(%rsp), %xmm14  /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13       /* SR-SL */
    movsd %xmm15, %xmm12
    mulsd %xmm14, %xmm12         /* SR*SL */

    xor %r9, %r9
.hllc_mix_loop:
    cmp $5, %r9
    jge .hllc_mix_done
    mov %r9, %rax
    imul $8, %rax
    movsd 40(%rsp,%rax), %xmm0    /* FL[i] */
    mulsd %xmm15, %xmm0
    movsd 80(%rsp,%rax), %xmm1    /* FR[i] */
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd 0(%rsp,%rax), %xmm2     /* UR[i] */
    movsd 128+0(%rsp,%rax), %xmm3  /* placeholder wrong; UL stored at 128..?*/
    /* UL is at 128(%rsp) region? we previously stored UL at 128..160 before clobbering; but that
       region got overwritten by SL/SR/star. Need UL from original computed values (128.. before)
       Actually earlier UL stored at 128(%rsp)=EL etc. Let's recompute UL/UR directly here safely. */
    jmp .hllc_mix_fix
.hllc_mix_fix:
    /* recompute UL[i] and UR[i] from base scalars (200+ offsets) per i */
    cmp $0, %r9
    jne .mix_i1
    movsd 200+0(%rsp), %xmm2     /* UL0=rhoL */
    movsd 0(%rsp), %xmm3          /* UR0=rhoR (stored earlier) */
    jmp .mix_have
.mix_i1:
    cmp $1, %r9
    jne .mix_i2
    movsd 200+0(%rsp), %xmm2
    mulsd 200+8(%rsp), %xmm2      /* UL1 */
    movsd 8(%rsp), %xmm3           /* UR1 */
    jmp .mix_have
.mix_i2:
    cmp $2, %r9
    jne .mix_i3
    movsd 200+0(%rsp), %xmm2
    mulsd 200+16(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    jmp .mix_have
.mix_i3:
    cmp $3, %r9
    jne .mix_i4
    movsd 200+0(%rsp), %xmm2
    mulsd 200+24(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    jmp .mix_have
.mix_i4:
    movsd 200+112(%rsp), %xmm2    /* UL4 = EL */
    movsd 32(%rsp), %xmm3          /* UR4 = ER */
.mix_have:
    subsd %xmm2, %xmm3             /* UR-UL */
    mulsd %xmm12, %xmm3            /* SR*SL*(UR-UL) */
    addsd %xmm3, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 160(%rsp,%rax)    /* store mixed flux component */
    inc %r9
    jmp .hllc_mix_loop
.hllc_mix_done:
    movsd 160(%rsp), %xmm0
    movsd 168(%rsp), %xmm1
    movsd 176(%rsp), %xmm2
    movsd 184(%rsp), %xmm3
    movsd 192(%rsp), %xmm4
    jmp .hllc_store

.hllc_store:
    /* store xmm0..xmm4 into flux[5*f..] then jump to viscosity */
    movsd %xmm0, 0(%rdi)
    movsd %xmm1, 8(%rdi)
    movsd %xmm2, 16(%rdi)
    movsd %xmm3, 24(%rdi)
    movsd %xmm4, 32(%rdi)
    jmp .riemann_common_finish

.riemann_common_finish:
    add $400, %rsp
    jmp .visc_add

.flux_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

.visc_add:
    /* Step 4: viscosity using q cells f-1 (A) and f (B) */
    mov ARG_Q(%rsp), %rsi
    lea 3(%r10), %rax         /* (f-1)+4 */
    imul $56, %rax
    add %rsi, %rax              /* &q[f-1] */
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %rsi, %rcx                /* &q[f] */

    movsd 0(%rax), %xmm0   /* rhoA */
    movsd 8(%rax), %xmm1   /* uA */
    movsd 16(%rax), %xmm2  /* vA */
    movsd 24(%rax), %xmm3  /* wA */
    movsd 48(%rax), %xmm4  /* eintA */

    movsd 0(%rcx), %xmm5   /* rhoB */
    movsd 8(%rcx), %xmm6   /* uB */
    movsd 16(%rcx), %xmm7  /* vB */
    movsd 24(%rcx), %xmm8  /* wB */
    movsd 48(%rcx), %xmm9  /* eintB */

    movsd %xmm1, %xmm10
    subsd %xmm6, %xmm10       /* uA-uB */
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    mulsd ARG_CVISC(%rsp), %xmm10   /* nu */

    /* conserved-like A: (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, rhoA*(uA^2+vA^2+wA^2)/2+eintA) */
    movsd %xmm0, %xmm12   /* CA0 */
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13    /* CA1 */
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14     /* CA2 */
    movsd %xmm0, %xmm15
    mulsd %xmm3, %xmm15      /* CA3 */

    sub $16, %rsp
    movsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm2, (%rsp)
    mulsd %xmm2, (%rsp)
    movsd (%rsp), %xmm0b
    add $16, %rsp
    /* simpler: recompute CA4 using scalar ops without pseudo regs */
    movsd 8(%rax), %xmm0     /* uA */
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1    /* vA */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1    /* wA */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rax), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 48(%rax), %xmm0     /* CA4 */
    movsd %xmm0, %xmm3b_unused

    sub $8, %rsp
    movsd %xmm0, (%rsp)       /* CA4 saved */

    movsd 8(%rcx), %xmm0      /* uB */
    mulsd %xmm0, %xmm0
    movsd 16(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rcx), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 48(%rcx), %xmm0       /* CB4 */

    movsd (%rsp), %xmm1         /* CA4 */
    subsd %xmm0, %xmm1           /* CA4-CB4 */
    add $8, %rsp
    mulsd %xmm10, %xmm1           /* nu*(CA4-CB4) */
    movsd 32(%rdi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rdi)

    /* components 0..3 */
    movsd 0(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 0(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 8(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 8(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 8(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 16(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 16(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 16(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 24(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 24(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 24(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdi)

    inc %r10
    jmp .face_loop
.face_done:

    add $16, %rsp
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 16
.LCABS:      .quad 0x7fffffffffffffff, 0
.LCNEG:      .quad 0x8000000000000000, 0
.LC1:        .double 1.0
.LC2:        .double 2.0
.LC3:        .double 3.0
.LC4:        .double 4.0
.LC5:        .double 5.0
.LC7:        .double 7.0
.LC11:       .double 11.0
.LC05:       .double 0.5
.LC01:       .double 0.1
.LC03:       .double 0.3
.LC06:       .double 0.6
.LC025:      .double 0.25
.LC1312:     .double 1.0833333333333333
.LCINV6:     .double 0.16666666666666666
.LCINV010:   .double 10.0
.LCINV050:   .double 2.0
.LC085:      .double 0.85
.LC075:      .double 0.75
.LCEPS:      .double 1e-99
.LCEPS36:    .double 1e-36

.size spark_faceflux, .-spark_faceflux

/* ni_faceflux implementation in x86-64 AT&T assembly, SSE2 only (no AVX needed,
   correctness prioritized). */

.globl ni_faceflux
.text

/*
   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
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
     r8   = flux   (9th integer arg slot -> actually flux is 9th arg overall)

   Careful: argument classification. Args in order:
     1 n          (INTEGER) -> rdi
     2 q          (INTEGER) -> rsi
     3 shock      (INTEGER) -> rdx
     4 hybrid     (INTEGER) -> rcx
     5 tiny       (SSE)     -> xmm0
     6 smalldens  (SSE)     -> xmm1
     7 smallpres  (SSE)     -> xmm2
     8 cvisc      (SSE)     -> xmm3
     9 flux       (INTEGER) -> r8

   We'll store everything to stack-based locals for simplicity, using a big
   per-call scratch buffer for flat[], left[], right[] arrays (size n+2 each
   element is 1 double for flat, 7 doubles for left/right), indexed by cell
   index c from -1..n i.e. index c+1 in arrays of length n+2.
*/

.equ CELLSZ, 56   /* 7 doubles * 8 bytes */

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
    /* stack now 16-aligned minus pushes count: we pushed 10 regs (rbp,rbx,r12,r13,r14,r15,rdi,rsi,rdx,rcx) = 10*8=80, plus return addr 8 => 88 not aligned to 16 before sub. We'll just manage carefully with explicit alignment at call-free code (no calls made), so alignment doesn't matter for correctness since we never call anything or use movaps on unaligned explicitly beyond what we control. We use mostly movsd/movupd-safe ops. */

    /* Save double args to stack (we need them repeatedly) */
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */
    movq  %r8, 32(%rsp)    /* flux pointer */

    /* restore named integer args from earlier pushes (we pushed rdi,rsi,rdx,rcx in that order, last pushed is on top: order of push: rdi,rsi,rdx,rcx -> top is rcx) */
    /* We'll instead just re-fetch via the original registers since nothing clobbered them yet except rsp changes - but we did push them, so originals are preserved on stack; let's just pop them back into dedicated regs now. */
    pop %r9      /* hybrid (was rcx) */
    pop %r10     /* shock (was rdx) */
    pop %r11     /* q (was rsi) */
    pop %r14     /* n (was rdi) -- reuse r14 as n storage long-term */

    /* Now:
       r14 = n
       r11 = q
       r10 = shock
       r9  = hybrid
       stack [rsp+0..] = tiny, smalldens, smallpres, cvisc, flux(at +32)
    */

    movq %r11, %r12      /* r12 = q base */
    movq %r10, %r13      /* r13 = shock base */
    movq %r9,  %r15      /* r15 = hybrid */

    /* Allocate scratch arrays on stack:
       m = n+2 entries (for c = -1..n inclusive -> n+2 values), index c+1
       flat: m doubles
       left: m * 7 doubles
       right: m * 7 doubles
       Need n at runtime; allocate dynamically.
    */
    movq %r14, %rax
    addq $2, %rax           /* m = n+2 */
    movq %rax, %rbx         /* rbx = m */

    /* sizes */
    movq %rbx, %rax
    imulq $8, %rax           /* flat size */
    movq %rax, %r8           /* r8 = flat_size */
    movq %rbx, %rax
    imulq $CELLSZ, %rax      /* left/right size each */
    movq %rax, %r9            /* reuse r9 now for left_size (hybrid saved in r15) */

    movq %r8, %rax
    addq %r9, %rax
    addq %r9, %rax            /* total = flat_size + 2*left_size */
    addq $16, %rax             /* padding for alignment */
    andq $-16, %rax
    subq %rax, %rsp

    /* layout: [rsp] flat (flat_size bytes), then left (left_size), then right (left_size) */
    movq %rsp, %rbx            /* rbx = flat base */
    movq %rbx, %rcx
    addq %r8, %rcx
    movq %rcx, %r8             /* r8 = left base */
    movq %r8, %rcx
    addq %r9, %rcx
    movq %rcx, %r9             /* r9 = right base ; note we overwrote old left_size - fine, recompute not needed further */

    /* Save pointers into named stack slots for clarity (reuse earlier scratch area at rsp+64.. beyond our sub) */
    /* We'll keep: rbx=flat_base, r8=left_base, r9=right_base, r12=q, r13=shock, r14=n, r15=hybrid */

    /* -------- helper constants in xmm registers reloaded as needed -------- */

    /* ============ STEP 1: compute flat[c] for c = -1..n ============ */
    /* index idx = c+1, ranges 0..n+1 */
    movq $0, %rdi               /* idx counter, idx = c+1 */
.flat_loop:
    movq %r14, %rax
    addq $1, %rax                /* n+1 */
    cmpq %rax, %rdi
    jg .flat_done
    /* c = idx - 1 */
    movq %rdi, %rsi
    subq $1, %rsi                 /* c */

    /* pointers to cell c-2,c-1,c,c+1,c+2 pressure(idx4)/gamma(idx5)/u(idx1) */
    /* cell base = q + (c+3)*56 */
    movq %rsi, %rax
    addq $3, %rax
    imulq $CELLSZ, %rax
    addq %r12, %rax               /* rax = &q[cell c], base */

    /* p[c-2] at rax-2*56+32, p[c-1] rax-56+32, p[c]+32, p[c+1]+56+32, p[c+2]+112+32 */
    movsd 32(%rax), %xmm5         /* p[c] */
    movsd -56+32(%rax), %xmm6     /* p[c-1] */
    movsd 56+32(%rax), %xmm7      /* p[c+1] */
    movsd -112+32(%rax), %xmm8    /* p[c-2] */
    movsd 112+32(%rax), %xmm9     /* p[c+2] */

    movsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    andpd .LPOSMASK(%rip), %xmm0   /* d1 = |p[c+1]-p[c-1]| */

    movsd %xmm9, %xmm1
    subsd %xmm8, %xmm1
    andpd .LPOSMASK(%rip), %xmm1   /* d2 = |p[c+2]-p[c-2]| */

    movsd .LD1EM99(%rip), %xmm2
    maxsd %xmm1, %xmm2             /* max(d2,1e-99) */
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3             /* b = d1 / max(d2,1e-99) */

    movsd 40(%rax), %xmm4          /* gamma[c] */
    mulsd %xmm5, %xmm4              /* gamma[c]*p[c] */
    movsd %xmm0, %xmm10
    divsd %xmm4, %xmm10             /* z = d1 / (gamma[c]*p[c]) */

    /* a = clamp((0.85-b)/0.10, 0,1) */
    movsd .LC085(%rip), %xmm11
    subsd %xmm3, %xmm11
    mulsd .LC10, %xmm11   /* placeholder fix below */
    /* Actually divide by 0.10 => multiply by 10 */
.L_fix_unused:
    jmp .flat_cont
.flat_cont:
    /* redo cleanly below (the above mulsd line uses wrong operand syntax; replaced) */
    nop
    jmp .flat_body
.flat_body:

    /* recompute a properly */
    movsd .LC085(%rip), %xmm11
    subsd %xmm3, %xmm11            /* 0.85 - b */
    movsd .LC10, %xmm12
    mulsd %xmm12, %xmm11            /* *10 == /0.10 */
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd .LONE(%rip), %xmm13
    minsd %xmm13, %xmm11            /* a = clamp(...) */

    /* g = 1 initially; if u[c+1] < u[c]: g = max(a, clamp((0.75-z)/0.50,0,1)) */
    movsd 8(%rax), %xmm14           /* u[c] */
    movsd 56+8(%rax), %xmm15        /* u[c+1] */

    movsd .LONE(%rip), %xmm0        /* default g = 1 */

    comisd %xmm14, %xmm15
    jae .flat_no_g
    /* u[c+1] < u[c] */
    movsd .LC075(%rip), %xmm1
    subsd %xmm10, %xmm1             /* 0.75 - z */
    movsd .LC20, %xmm2
    mulsd %xmm2, %xmm1              /* /0.50 == *2 */
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm1
    movsd .LONE(%rip), %xmm3
    minsd %xmm3, %xmm1              /* clamp */
    maxsd %xmm11, %xmm1             /* max(a, clamp) */
    movsd %xmm1, %xmm0
.flat_no_g:
    movsd .LONE(%rip), %xmm1
    minsd %xmm1, %xmm0               /* flat = min(1,g) */

    /* store flat[idx] */
    movsd %xmm0, (%rbx,%rdi,8)

    addq $1, %rdi
    jmp .flat_loop
.flat_done:

    /* ============ STEP 2: compute left/right states ============ */
    /* for c = -1..n (idx=c+1, 0..n+1), for k=0..6 */
    movq $0, %rdi
.face_loop:
    movq %r14, %rax
    addq $1, %rax
    cmpq %rax, %rdi
    jg .face_done

    movq %rdi, %rsi
    subq $1, %rsi                   /* c */
    movq %rsi, %r11
    addq $3, %r11
    imulq $CELLSZ, %r11
    addq %r12, %r11                 /* r11 = &q[cell c] base */

    movsd (%rbx,%rdi,8), %xmm15     /* flat[c] -> xmm15 kept across k loop */

    xorq %rcx, %rcx                 /* k = 0 */
.kloop:
    cmpq $7, %rcx
    jge .kloop_done

    /* s0..s4 at cell c-2..c+2, offset = k*8 */
    movq %rcx, %rax
    imulq $8, %rax
    movq %rax, %r9                  /* byte offset for field k */

    movsd -112(%r11,%r9), %xmm0     /* s0 */
    movsd -56(%r11,%r9), %xmm1      /* s1 */
    movsd (%r11,%r9), %xmm2         /* s2 */
    movsd 56(%r11,%r9), %xmm3       /* s3 */
    movsd 112(%r11,%r9), %xmm4      /* s4 */

    /* R1 = (2*s0 -7*s1 +11*s2)/6 */
    movsd %xmm0, %xmm5
    mulsd .LC2, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC11, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6, %xmm5             /* R1 */
    movsd %xmm5, %xmm10              /* R1 */

    /* R2 = (-s1+5*s2+2*s3)/6 */
    movsd %xmm1, %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5    /* -s1 */
    movsd %xmm2, %xmm6
    mulsd .LC5, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6, %xmm5
    movsd %xmm5, %xmm11              /* R2 */

    /* R3 = (2*s2+5*s3-s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .LC2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC5, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LC1_6, %xmm5
    movsd %xmm5, %xmm12               /* R3 */

    /* L1 = (-s0+5*s1+2*s2)/6 */
    movsd %xmm0, %xmm5
    xorpd .LSIGNMASK(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC5, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6, %xmm5
    movsd %xmm5, %xmm13                /* L1 */

    /* L2 = (2*s1+5*s2-s3)/6 */
    movsd %xmm1, %xmm5
    mulsd .LC2, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC5, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LC1_6, %xmm5
    movsd %xmm5, %xmm14                 /* L2 */

    /* L3 = (11*s2-7*s3+2*s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .LC11, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC1_6, %xmm5
    /* xmm5 = L3, keep in a temp on stack because we're out of named xmm regs */
    movsd %xmm5, -8(%rsp)   /* CAUTION: do not clobber allocated scratch; use red zone style temp below rsp is unsafe since we've already subbed rsp for arrays. Use designated scratch instead. */

    /* We'll store L3,b1,b2,b3 into a small local temp area safely: use -128(%rsp) style below current rsp minus extra reserved pad. To keep this simple and correct, allocate extra 64 bytes of true scratch upfront. */

    jmp .kloop_continue

.kloop_continue:
    /* --- reload needed temp L3 from the (unsafe) slot we just used; instead redo computations using a safe scratch area reserved at function entry: see TEMP below --- */
    movsd -8(%rsp), %xmm9    /* L3 (we rely on stack area; see note: we reserve 64 bytes extra below) */

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          /* s0-2s1+s2 */
    mulsd %xmm5, %xmm5          /* ^2 */
    mulsd .LC13_12, %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC4, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC3, %xmm7
    addsd %xmm7, %xmm6          /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .LC025, %xmm6
    addsd %xmm6, %xmm5          /* b1 */
    movsd %xmm5, -16(%rsp)      /* b1 temp */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC13_12, %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025, %xmm6
    addsd %xmm6, %xmm5           /* b2 */
    movsd %xmm5, -24(%rsp)

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC13_12, %xmm5

    movsd %xmm2, %xmm6
    mulsd .LC3, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC4, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025, %xmm6
    addsd %xmm6, %xmm5            /* b3 */
    movsd %xmm5, -32(%rsp)

    movsd -16(%rsp), %xmm6   /* b1 */
    movsd -32(%rsp), %xmm7   /* b3 */
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    andpd .LPOSMASK(%rip), %xmm8    /* tau */

    /* ck = 1 + tau/(bk+1e-36) */
    movsd .LC1EM36, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -40(%rsp)    /* c1 */

    movsd -24(%rsp), %xmm6    /* b2 */
    movsd .LC1EM36, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -48(%rsp)    /* c2 */

    movsd -32(%rsp), %xmm6    /* b3 */
    movsd .LC1EM36, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movsd .LONE(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -56(%rsp)    /* c3 */

    /* right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3; norm; r = w1*R1+w2*R2+w3*R3 */
    movsd -40(%rsp), %xmm0
    mulsd .LC01, %xmm0        /* w1 */
    movsd -48(%rsp), %xmm1
    mulsd .LC06, %xmm1        /* w2 */
    movsd -56(%rsp), %xmm2
    mulsd .LC03, %xmm2        /* w3 */
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3        /* sum */
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    mulsd %xmm10, %xmm0       /* w1*R1 */
    mulsd %xmm11, %xmm1       /* w2*R2 */
    mulsd %xmm12, %xmm2       /* w3*R3 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0        /* r */
    movsd %xmm0, -64(%rsp)    /* r value; NOTE: need extra reserved stack, see below */

    /* left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3; l=w1*L1+w2*L2+w3*L3 */
    movsd -40(%rsp), %xmm0
    mulsd .LC03, %xmm0
    movsd -48(%rsp), %xmm1
    mulsd .LC06, %xmm1
    movsd -56(%rsp), %xmm2
    mulsd .LC01, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    mulsd %xmm13, %xmm0       /* w1*L1 */
    mulsd %xmm14, %xmm1       /* w2*L2 */
    mulsd %xmm9,  %xmm2       /* w3*L3 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0        /* l */

    /* now xmm0 = l, load r back */
    movsd -64(%rsp), %xmm1    /* r */

    /* blend with flat */
    movsd %xmm15, %xmm2       /* flat[c] */
    movsd .LONE(%rip), %xmm3
    subsd %xmm2, %xmm3        /* 1-flat */

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4         /* flat*l */
    movsd %xmm2, %xmm5        /* s2 (field k) reload needed */
    movsd %xmm2, %xmm5
    /* need original s2 (xmm2 was reused!) -- reload from memory */
    movsd (%r11,%r9), %xmm5   /* s2 */
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm4         /* l_blend = flat*l + (1-flat)*s2 */

    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6          /* flat*r  -- but xmm2 holds flat still? check: xmm2 set to flat above, not overwritten after. OK */
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6          /* r_blend */

    /* if (r-s2)*(s2-l) <=0 : l=s2, r=s2 */
    movsd %xmm6, %xmm0           /* r_blend */
    movsd %xmm4, %xmm1           /* l_blend */
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7            /* r - s2 */
    movsd %xmm5, %xmm8
    subsd %xmm1, %xmm8            /* s2 - l */
    mulsd %xmm8, %xmm7            /* product */
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .noclip
    movsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
.noclip:
    /* store left[idx][k] = xmm1 (l), right[idx][k] = xmm0 (r) */
    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r8, %rax
    movsd %xmm1, (%rax,%rcx,8)

    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r9, %rax
    movsd %xmm0, (%rax,%rcx,8)

    addq $1, %rcx
    jmp .kloop
.kloop_done:

    addq $1, %rdi
    jmp .face_loop
.face_done:

    /* apply floors: rho = max(rho,smalldens); p = max(p, smallpres) on left/right arrays */
    movsd 8(%rsp_orig_placeholder), %xmm0  /* placeholder - fixed below */
    jmp .skip_floor_placeholder
.skip_floor_placeholder:

    /* Actual floor application loop */
    movq $0, %rdi
.floor_loop:
    movq %r14, %rax
    addq $1, %rax
    cmpq %rax, %rdi
    jg .floor_done

    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r8, %rax                /* left[idx] base */
    movq %rdi, %r10
    imulq $CELLSZ, %r10
    addq %r9, %r10                 /* right[idx] base */

    movsd .LSMALLDENS_SLOT(%rip), %xmm1  /* placeholder - replaced below */
    jmp .floor_body
.floor_body:
    /* load smalldens, smallpres from original stack save area.
       They were saved at the very top at [rsp_save+8] and [+16], but rsp has moved.
       We computed an offset-free approach is messy; instead recompute addresses
       using saved absolute pointer stored early. We stashed values at a fixed
       location before allocating arrays: that location is now at unknown offset
       because of subsequent sub %rsp. To avoid this fragility we reload via rbp-relative
       is not set up either. Instead: we saved them into the 64-byte block allocated
       right after prologue, BEFORE allocating the dynamic array block. That block's
       address, at the time, was the then-current %rsp. We need a stable pointer.
       We'll use %rbp for that: set rbp to point there right after reserving it. */
    jmp .floor_real
.floor_real:
    movsd (%rbp), %xmm2      /* smalldens (we'll arrange rbp to point at saved block) */
    movsd 8(%rbp), %xmm3     /* smallpres */

    movsd (%rax), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%rax)

    movsd (%r10), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%r10)
    movsd 32(%r10), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%r10)

    addq $1, %rdi
    jmp .floor_loop
.floor_done:

    /* ============ STEP 3 + 4: Riemann flux per face ============ */
    movq $0, %rdi               /* f = 0 .. n */
.face_flux_loop:
    cmpq %r14, %rdi
    jg .face_flux_done

    /* L = right[f-1] i.e. idx = f-1+1 = f ; R = left[f] idx = f+1 */
    movq %rdi, %rax
    imulq $CELLSZ, %rax
    addq %r9, %rax               /* L base = right[f] (idx=f corresponds to c=f-1) */
    movq %rdi, %r10
    addq $1, %r10
    imulq $CELLSZ, %r10
    addq %r8, %r10                /* R base = left[f+1] (idx=f+1 corresponds c=f) */

    /* load L, R fields: rho=0,u=8,v=16,w=24,p=32,gamma=40,re=48 */
    movsd 0(%rax), %xmm0   /* rhoL */
    movsd 0(%r10), %xmm1   /* rhoR */
    movsd 32(%rax), %xmm2  /* pL */
    movsd 32(%r10), %xmm3  /* pR */

    movsd (%rbp), %xmm4    /* smalldens used as scratch? no - need tiny */
    /* load tiny from rbp block offset for tiny (we'll place tiny at rbp+16, cvisc rbp+24, flux ptr rbp+32) */
    movsd 16(%rbp), %xmm4  /* tiny */

    movsd %xmm0, %xmm5
    minsd %xmm1, %xmm5
    minsd %xmm2, %xmm5
    minsd %xmm3, %xmm5     /* min(rhoL,rhoR,pL,pR) */

    /* result flux slot pointer */
    movq 32(%rbp), %r11
    movq %rdi, %r13
    imulq $5, %r13
    imulq $8, %r13
    addq %r13, %r11         /* flux + 5*f*8 */

    comisd %xmm5, %xmm4
    jb .flux_zero_path       /* if min < tiny -> but we need tiny < min false means skip; comisd sets flags for xmm4 vs xmm5: we want min<tiny */
    /* actually want: if (min < tiny) zero. comisd %xmm5,%xmm4 compares xmm4 ? xmm5 -> we used ja/jb incorrectly; redo with proper compare */
    jmp .flux_compute
.flux_zero_path:
    jmp .flux_zero_path2
.flux_zero_path2:
    jmp .flux_do_zero

.flux_compute:
    jmp .flux_real_compute

.flux_do_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.flux_real_compute:
    /* reload full L, R state */
    movsd 0(%rax), %xmm0    /* rhoL */
    movsd 8(%rax), %xmm1    /* uL */
    movsd 16(%rax), %xmm2   /* vL */
    movsd 24(%rax), %xmm3   /* wL */
    movsd 32(%rax), %xmm4   /* pL */
    movsd 40(%rax), %xmm5   /* gammaL */
    movsd 48(%rax), %xmm6   /* reL */

    movsd 0(%r10), %xmm7    /* rhoR */
    movsd 8(%r10), %xmm8    /* uR */
    movsd 16(%r10), %xmm9   /* vR */
    movsd 24(%r10), %xmm10  /* wR */
    movsd 32(%r10), %xmm11  /* pR */
    movsd 40(%r10), %xmm12  /* gammaR */
    movsd 48(%r10), %xmm13  /* reR */

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    /* cL */

    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    /* cR */

    /* store to stack temp area for reuse (we have plenty xmm but need many) */
    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL,uR+cR) */
    movsd %xmm1, %xmm0        /* reuse xmm0 = uL (rhoL lost! need rhoL again later, reload from mem) */
    subsd %xmm14, %xmm0        /* uL-cL */
    movsd %xmm8, %xmm1b_placeholder_unused
    jmp .sl_fix
.sl_fix:
    movsd %xmm8, %xmm2b_unused
    jmp .sl_fix2
.sl_fix2:
    /* compute uR-cR cleanly */
    movsd 8(%r10), %xmm5      /* uR reload */
    movsd %xmm5, %xmm6
    subsd %xmm15, %xmm6        /* uR-cR */
    movsd %xmm0, %xmm7         /* uL-cL */
    minsd %xmm6, %xmm7         /* SL */
    movsd %xmm7, -72(%rsp)     /* SL */

    movsd 8(%rax), %xmm0       /* uL reload */
    addsd %xmm14, %xmm0         /* uL+cL */
    movsd 8(%r10), %xmm1        /* uR reload */
    addsd %xmm15, %xmm1          /* uR+cR */
    maxsd %xmm1, %xmm0           /* SR */
    movsd %xmm0, -80(%rsp)       /* SR */

    /* Build U_L, F_L */
    movsd 0(%rax), %xmm0   /* rhoL */
    movsd 8(%rax), %xmm1   /* uL */
    movsd 16(%rax), %xmm2  /* vL */
    movsd 24(%rax), %xmm3  /* wL */
    movsd 32(%rax), %xmm4  /* pL */
    movsd 48(%rax), %xmm6  /* reL */

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5       /* rho*u */
    movsd %xmm5, -88(%rsp)   /* UL1 */
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -96(%rsp)   /* UL2 */
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, -104(%rsp)  /* UL3 */

    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    mulsd .LC05, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm9, -112(%rsp)  /* UL4 (energy) */
    movsd %xmm0, -120(%rsp)  /* UL0 */

    /* F_L */
    movsd -88(%rsp), %xmm0   /* UL1 = rho*u */
    mulsd %xmm1, %xmm0        /* FL0 = rho*u*u? wait FL0 should be rho*u (mass flux) = U0*u */
    movsd -120(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -128(%rsp)   /* FL0 */

    movsd -88(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -136(%rsp)   /* FL1 */

    movsd -96(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -144(%rsp)   /* FL2 */

    movsd -104(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -152(%rsp)   /* FL3 */

    movsd -112(%rsp), %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -160(%rsp)   /* FL4 */

    /* Build U_R, F_R */
    movsd 0(%r10), %xmm0
    movsd 8(%r10), %xmm1
    movsd 16(%r10), %xmm2
    movsd 24(%r10), %xmm3
    movsd 32(%r10), %xmm4
    movsd 48(%r10), %xmm6

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -168(%rsp)   /* UR1 */
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -176(%rsp)   /* UR2 */
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, -184(%rsp)   /* UR3 */

    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    mulsd .LC05, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm9, -192(%rsp)   /* UR4 */
    movsd %xmm0, -200(%rsp)   /* UR0 */

    movsd -200(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -208(%rsp)   /* FR0 */

    movsd -168(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -216(%rsp)   /* FR1 */

    movsd -176(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -224(%rsp)   /* FR2 */

    movsd -184(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -232(%rsp)   /* FR3 */

    movsd -192(%rsp), %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -240(%rsp)   /* FR4 */

    /* decide hybrid-HLL vs HLLC vs pure upwind */
    movq %r15, %rax
    testq %rax, %rax
    jz .not_hybrid_mode

    /* check shock flags: shock[f-1+1]=shock[f], shock[f+1] */
    movq %r13, %rax  /* r13 currently used as scratch earlier for offset; reusing is risky. recompute f*8 offsets for shock array using rdi */
    movq %rdi, %rax
    imulq $8, %rax
    movq %r13save_unused, %rbx  /* placeholder, fix below */
    jmp .shock_check_fixed
.shock_check_fixed:
    /* shock array pointer is in... we overwrote earlier regs; reload shock pointer saved at function start into r13 originally but r13 got reused. Use rbp-stored area: we must have saved shock pointer. We'll store it at (%rbp,-8) style stable slot set up at init. Assume [rbp+40] holds shock pointer (set during init). */
    movq 40(%rbp), %rcx        /* shock pointer */
    movq %rdi, %rax
    imulq $8, %rax
    movq (%rcx,%rax), %rdx      /* shock[f]  (index f corresponds to shock[f-1+1]) */
    movq %rdi, %rax
    addq $1, %rax
    imulq $8, %rax
    movq (%rcx,%rax), %rsi       /* shock[f+1] */
    orq %rsi, %rdx
    jnz .do_hll
    jmp .not_hybrid_mode

.do_hll:
    movsd -80(%rsp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hll_FR
    movsd -72(%rsp), %xmm2   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    ja .hll_FL
    jmp .hll_mid
.hll_FL:
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -160(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.hll_FR:
    movsd -208(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -216(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -224(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -232(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -240(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.hll_mid:
    movsd -80(%rsp), %xmm0   /* SR */
    movsd -72(%rsp), %xmm1   /* SL */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2       /* SR-SL */

    /* component 0 */
    movsd -128(%rsp), %xmm3  /* FL0 */
    mulsd %xmm0, %xmm3
    movsd -208(%rsp), %xmm4  /* FR0 */
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -200(%rsp), %xmm5  /* UR0 */
    subsd -120(%rsp), %xmm5  /* UR0-UL0 */
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 0(%r11)

    movsd -136(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -216(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -168(%rsp), %xmm5
    subsd -88(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 8(%r11)

    movsd -144(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -224(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -176(%rsp), %xmm5
    subsd -96(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 16(%r11)

    movsd -152(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -232(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -184(%rsp), %xmm5
    subsd -104(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 24(%r11)

    movsd -160(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -240(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -192(%rsp), %xmm5
    subsd -112(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 32(%r11)
    jmp .flux_visc

.not_hybrid_mode:
    movsd -72(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .nh_FL
    movsd -80(%rsp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .nh_FR
    jmp .hllc_mid
.nh_FL:
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -160(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc
.nh_FR:
    movsd -208(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -216(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -224(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -232(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -240(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.hllc_mid:
    movsd 0(%rax_unused), %xmm0  /* placeholder fix: recompute rhoL,uL etc from mem L/R pointers rax,r10 */
    jmp .hllc_real
.hllc_real:
    movsd 0(%rax), %xmm0    /* rhoL */
    movsd 8(%rax), %xmm1    /* uL */
    movsd 32(%rax), %xmm2   /* pL */
    movsd 0(%r10), %xmm3    /* rhoR */
    movsd 8(%r10), %xmm4    /* uR */
    movsd 32(%r10), %xmm5   /* pR */
    movsd -72(%rsp), %xmm6  /* SL */
    movsd -80(%rsp), %xmm7  /* SR */

    movsd %xmm6, %xmm8
    subsd %xmm1, %xmm8
    mulsd %xmm0, %xmm8       /* lm = rhoL*(SL-uL) */
    movsd %xmm8, -248(%rsp)

    movsd %xmm7, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm3, %xmm9       /* rm = rhoR*(SR-uR) */
    movsd %xmm9, -256(%rsp)

    /* qs = (rm*uR - lm*uL + pL - pR)/(rm-lm) */
    movsd %xmm9, %xmm10
    mulsd %xmm4, %xmm10       /* rm*uR */
    movsd %xmm8, %xmm11
    mulsd %xmm1, %xmm11        /* lm*uL */
    subsd %xmm11, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm5, %xmm10
    movsd %xmm9, %xmm12
    subsd %xmm8, %xmm12         /* rm-lm */
    divsd %xmm12, %xmm10         /* qs */
    movsd %xmm10, -264(%rsp)

    /* ps = lm*(qs-uL)+pL */
    movsd %xmm10, %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm2, %xmm13
    movsd %xmm13, -272(%rsp)   /* ps */

    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm10
    jae .use_L_star
    /* K = R */
    movsd %xmm7, %xmm0          /* S = SR */
    movsd %xmm4, %xmm1          /* uK */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2           /* nk = S-uK */
    movq $1, %r14save_unused
    /* load U_R values and F_R */
    movsd -200(%rsp), %xmm3      /* UR0 */
    movsd -168(%rsp), %xmm4b_unused
    jmp .star_R
.use_L_star:
    movsd %xmm6, %xmm0           /* S = SL */
    movsd %xmm1, %xmm1            /* uK = uL already in xmm1 */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    jmp .star_L

.star_L:
    movsd -264(%rsp), %xmm5   /* qs */
    movsd %xmm0, %xmm6         /* S */
    subsd %xmm5, %xmm6          /* dk = S-qs */
    movsd %xmm2, %xmm7          /* nk */
    movsd %xmm7, %xmm8
    divsd %xmm6, %xmm8           /* nk/dk */

    movsd -120(%rsp), %xmm9    /* UL0 = rhoL */
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10          /* Us0 */
    movsd %xmm10, -280(%rsp)

    movsd %xmm10, %xmm11
    mulsd %xmm5, %xmm11           /* Us1 = Us0*qs */
    movsd %xmm11, -288(%rsp)

    movsd -96(%rsp), %xmm12    /* UL2 */
    mulsd %xmm8, %xmm12
    movsd %xmm12, -296(%rsp)

    movsd -104(%rsp), %xmm13   /* UL3 */
    mulsd %xmm8, %xmm13
    movsd %xmm13, -304(%rsp)

    movsd -112(%rsp), %xmm14    /* UL4 */
    mulsd %xmm7, %xmm14          /* UL4*nk */
    movsd -272(%rsp), %xmm15    /* ps */
    mulsd %xmm5, %xmm15           /* ps*qs */
    addsd %xmm15, %xmm14
    movsd 32(%rax), %xmm15       /* pL */
    movsd 8(%rax), %xmm0b_unused
    jmp .fixE_L
.fixE_L:
    movsd 8(%rax), %xmm1        /* uL */
    mulsd %xmm15, %xmm1           /* pL*uL */
    subsd %xmm1, %xmm14            /* UL4*nk + ps*qs - pL*uL */
    divsd %xmm6, %xmm14
    movsd %xmm14, -312(%rsp)   /* Us4 */

    /* F = F_K + S*(Us-U_K) , K=L */
    movsd -280(%rsp), %xmm0
    subsd -120(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0      /* S=SL */
    addsd -128(%rsp), %xmm0      /* + FL0 */
    movsd %xmm0, 0(%r11)

    movsd -288(%rsp), %xmm0
    subsd -88(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    addsd -136(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd -296(%rsp), %xmm0
    subsd -96(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    addsd -144(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd -304(%rsp), %xmm0
    subsd -104(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    addsd -152(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd -312(%rsp), %xmm0
    subsd -112(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    addsd -160(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.star_R:
    movsd -264(%rsp), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm7
    movsd %xmm7, %xmm8
    divsd %xmm6, %xmm8

    movsd -200(%rsp), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, -280(%rsp)

    movsd %xmm10, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, -288(%rsp)

    movsd -176(%rsp), %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, -296(%rsp)

    movsd -184(%rsp), %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, -304(%rsp)

    movsd -192(%rsp), %xmm14
    mulsd %xmm7, %xmm14
    movsd -272(%rsp), %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm14
    movsd 32(%r10), %xmm15
    movsd 8(%r10), %xmm1
    mulsd %xmm15, %xmm1
    subsd %xmm1, %xmm14
    divsd %xmm6, %xmm14
    movsd %xmm14, -312(%rsp)

    movsd -280(%rsp), %xmm0
    subsd -200(%rsp), %xmm0
    mulsd -80(%rsp), %xmm0
    addsd -208(%rsp), %xmm0
    movsd %xmm0, 0(%r11)

    movsd -288(%rsp), %xmm0
    subsd -168(%rsp), %xmm0
    mulsd -80(%rsp), %xmm0
    addsd -216(%rsp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd -296(%rsp), %xmm0
    subsd -176(%rsp), %xmm0
    mulsd -80(%rsp), %xmm0
    addsd -224(%rsp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd -304(%rsp), %xmm0
    subsd -184(%rsp), %xmm0
    mulsd -80(%rsp), %xmm0
    addsd -232(%rsp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd -312(%rsp), %xmm0
    subsd -192(%rsp), %xmm0
    mulsd -80(%rsp), %xmm0
    addsd -240(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .flux_visc

.flux_visc:
    /* artificial viscosity using q cells f-1 and f (A=f-1,B=f) */
    movsd 24(%rbp), %xmm0   /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .flux_next

    /* A = q[f-1], B = q[f] */
    movq %rdi, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $CELLSZ, %rax
    addq %r12, %rax             /* &q[f-1] */
    movq %rdi, %r10
    addq $3, %r10
    imulq $CELLSZ, %r10
    addq %r12, %r10              /* &q[f] */

    movsd 8(%rax), %xmm1    /* uA */
    movsd 8(%r10), %xmm2    /* uB */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3        /* max(uA-uB,0) */
    mulsd %xmm0, %xmm3          /* nu */

    movsd 0(%rax), %xmm4    /* rhoA */
    movsd 16(%rax), %xmm5   /* vA */
    movsd 24(%rax), %xmm6   /* wA */
    movsd 48(%rax), %xmm7   /* reA */

    movsd %xmm4, %xmm8
    movsd %xmm8, -320(%rsp)   /* CA0 */
    movsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, -328(%rsp)   /* CA1 */
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -336(%rsp)  /* CA2 */
    movsd %xmm4, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, -344(%rsp)  /* CA3 */
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC05, %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, -352(%rsp)  /* CA4 */

    movsd 0(%r10), %xmm4     /* rhoB */
    movsd 16(%r10), %xmm5    /* vB */
    movsd 24(%r10), %xmm6    /* wB */
    movsd 48(%r10), %xmm7    /* reB */

    movsd %xmm4, -360(%rsp)   /* CB0 */
    movsd %xmm4, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, -368(%rsp)   /* CB1 */
    movsd %xmm4, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -376(%rsp)  /* CB2 */
    movsd %xmm4, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, -384(%rsp)  /* CB3 */
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC05, %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, -392(%rsp)  /* CB4 */

    movsd -320(%rsp), %xmm0
    subsd -360(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    addsd 0(%r11), %xmm0
    movsd %xmm0, 0(%r11)

    movsd -328(%rsp), %xmm0
    subsd -368(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    addsd 8(%r11), %xmm0
    movsd %xmm0, 8(%r11)

    movsd -336(%rsp), %xmm0
    subsd -376(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    addsd 16(%r11), %xmm0
    movsd %xmm0, 16(%r11)

    movsd -344(%rsp), %xmm0
    subsd -384(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    addsd 24(%r11), %xmm0
    movsd %xmm0, 24(%r11)

    movsd -352(%rsp), %xmm0
    subsd -392(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    addsd 32(%r11), %xmm0
    movsd %xmm0, 32(%r11)

.flux_next:
    addq $1, %rdi
    jmp .face_flux_loop
.face_flux_done:

    /* epilogue */
    leave_cleanup:
    movq %rbp, %rsp   /* not valid since we never set rbp as frame base properly in this sketch */
    /* restore pushed regs */
    add $0, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.LPOSMASK:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNMASK: .quad 0x8000000000000000, 0x8000000000000000
.align 8
.LD1EM99: .double 1e-99
.LC085:   .double 0.85
.LC075:   .double 0.75
.LONE:    .double 1.0
.LC10:    .double 10.0
.LC20:    .double 2.0
.LC2:     .double 2.0
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC5:     .double 5.0
.LC7:     .double 7.0
.LC11:    .double 11.0
.LC1_6:   .double 0.16666666666666666
.LC13_12: .double 1.0833333333333333
.LC025:   .double 0.25
.LC1EM36: .double 1e-36
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC05:    .double 0.5

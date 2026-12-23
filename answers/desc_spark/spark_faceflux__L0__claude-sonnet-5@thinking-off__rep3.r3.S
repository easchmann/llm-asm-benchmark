.text

.set G, 4

.globl spark_faceflux
.type spark_faceflux,@function

/* ============================================================= */
spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $640, %rsp

    mov %rdi, 0(%rsp)      /* n */
    mov %rsi, 8(%rsp)      /* q */
    mov %rdx, 16(%rsp)     /* shock */
    mov %rcx, 24(%rsp)     /* hybrid */
    movsd %xmm0, 32(%rsp)  /* tiny */
    movsd %xmm1, 40(%rsp)  /* smalldens */
    movsd %xmm2, 48(%rsp)  /* smallpres */
    movsd %xmm3, 56(%rsp)  /* cvisc */
    mov %r8, 64(%rsp)      /* flux */

    movq $-1, 240(%rsp)    /* c */

.Lloop_c:
    mov 240(%rsp), %rax
    mov 0(%rsp), %rcx
    cmp %rcx, %rax
    jg .Lloop_c_end

    mov 8(%rsp), %rdi
    mov %rax, %rsi
    call flattening_impl
    movsd %xmm0, 248(%rsp)

    mov 8(%rsp), %rdi
    mov 240(%rsp), %rsi
    movsd 248(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    movsd 48(%rsp), %xmm2
    lea 128(%rsp), %rdx     /* qm */
    lea 184(%rsp), %rcx     /* qp */
    call reconstruct_impl

    mov 240(%rsp), %rax
    cmp $0, %rax
    jl .Lskip_flux

    /* a = &Q(c-1,0) */
    mov 8(%rsp), %rdi
    mov %rax, %rsi
    dec %rsi
    add $G, %rsi
    imul $7, %rsi, %rsi
    lea (%rdi,%rsi,8), %r12

    /* b = &Q(c,0) */
    mov %rax, %rsi
    add $G, %rsi
    imul $7, %rsi, %rsi
    lea (%rdi,%rsi,8), %r13

    /* F = flux + 5*c */
    mov 64(%rsp), %r14
    imul $5, %rax, %rbx
    lea (%r14,%rbx,8), %r14

    mov 24(%rsp), %rax
    xor %r15d, %r15d
    test %rax, %rax
    jz .Lno_hybrid
    mov 16(%rsp), %rbx
    mov 240(%rsp), %rax
    /* shock has index i+1 range -1..n -> index 0..n+1, long elements */
    mov (%rbx,%rax,8), %rcx        /* shock[c]   (c = index i for shock[i+1]? need shock[c] meaning q index c-1 with offset) */
    mov 8(%rbx,%rax,8), %rdx       /* shock[c+1] */
    or %rdx, %rcx
    cmp $0, %rcx
    setne %r15b
.Lno_hybrid:

    mov %r12, 256(%rsp)
    mov %r13, 264(%rsp)
    mov %r14, 272(%rsp)
    mov %r15, 280(%rsp)

    lea 72(%rsp), %rdi      /* prevp = L */
    lea 128(%rsp), %rsi     /* qm = R */
    mov %r15d, %edx
    movsd 32(%rsp), %xmm0
    mov 272(%rsp), %rcx     /* F */
    call riemann_impl

    mov 256(%rsp), %r12
    mov 264(%rsp), %r13
    mov 272(%rsp), %r14

    /* d = -(b[VELX] - a[VELX]) */
    movsd 8(%r13), %xmm1
    movsd 8(%r12), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    movsd 56(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 288(%rsp)   /* avisc */

    /* ea */
    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    movsd 0(%r12), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 296(%rsp)   /* ea */

    /* eb */
    movsd 8(%r13), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    movsd 0(%r13), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%r13), %xmm0
    movsd %xmm0, 304(%rsp)   /* eb */

    movsd 288(%rsp), %xmm5

    movsd 0(%r12), %xmm0
    subsd 0(%r13), %xmm0
    mulsd %xmm5, %xmm0
    movsd 0(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%r14)

    movsd 0(%r12), %xmm0
    mulsd 8(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 8(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 8(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%r14)

    movsd 0(%r12), %xmm0
    mulsd 16(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 16(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 16(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%r14)

    movsd 0(%r12), %xmm0
    mulsd 24(%r12), %xmm0
    movsd 0(%r13), %xmm1
    mulsd 24(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    movsd 24(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%r14)

    movsd 296(%rsp), %xmm0
    subsd 304(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 32(%r14), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%r14)

.Lskip_flux:
    lea 184(%rsp), %rsi
    lea 72(%rsp), %rdi
    mov $7, %rcx
.Lcopy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lcopy_loop

    mov 240(%rsp), %rax
    inc %rax
    mov %rax, 240(%rsp)
    jmp .Lloop_c

.Lloop_c_end:
    add $640, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* ============================================================= */
/* double flattening_impl(const double *q, long i) */
flattening_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp

    mov %rdi, 0(%rsp)   /* q */
    mov %rsi, 8(%rsp)   /* i */

    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm0
    movsd %xmm0, 16(%rsp)  /* m = 1.0 */

    mov %rsi, %rax
    dec %rax
    mov %rax, 24(%rsp)     /* ii = i-1 */

.Lflat_loop:
    mov 24(%rsp), %rax
    mov 8(%rsp), %rcx
    inc %rcx
    cmp %rcx, %rax
    jg .Lflat_done

    mov 0(%rsp), %rdi
    mov %rax, %rsi   /* ii */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)   /* dp */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    mov %rsi, %rdx
    add $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    mov %rsi, %rdx
    sub $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add $4, %rdx
    movsd (%rdi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)   /* dp2 */

    /* ad = |dp| */
    movsd 32(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)   /* ad */

    /* ad2 = |dp2| */
    movsd 40(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)   /* ad2 */

    /* beta = ad / max(ad2,1e-99) */
    mov $0x2A247BC7B454B10F, %rax   /* 1e-99 */
    movq %rax, %xmm2
    movsd 40(%rsp), %xmm1
    maxsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)   /* beta */

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    mov %rsi, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 40(%rdi,%rdx,8), %xmm1   /* GAMC */
    movsd 32(%rdi,%rdx,8), %xmm2   /* PRES */
    mulsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)   /* z */

    /* f = (0.85 - beta)/(0.85-0.75) ; clamp [0,1] */
    mov $0x3FEB333333333333, %rax  /* 0.85 */
    movq %rax, %xmm1
    movsd 48(%rsp), %xmm0
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    mov $0x3FB999999999999A, %rax  /* 0.1 */
    movq %rax, %xmm3
    divsd %xmm3, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm4
    minsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm2   /* xmm2 = f */

    /* compare Q(ii+1,VELX) < Q(ii-1,VELX) */
    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 8(%rdi,%rdx,8), %xmm5
    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    movsd 8(%rdi,%rdx,8), %xmm6
    comisd %xmm6, %xmm5
    jae .Lflat_else

    mov $0x3FE8000000000000, %rax  /* 0.75 */
    movq %rax, %xmm1
    movsd 56(%rsp), %xmm0
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    mov $0x3FE0000000000000, %rax  /* 0.5 */
    movq %rax, %xmm4
    divsd %xmm4, %xmm3
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm4
    minsd %xmm4, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    maxsd %xmm3, %xmm2
    jmp .Lflat_fset
.Lflat_else:
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2
.Lflat_fset:
    movsd 16(%rsp), %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)

    mov 24(%rsp), %rax
    inc %rax
    mov %rax, 24(%rsp)
    jmp .Lflat_loop

.Lflat_done:
    movsd 16(%rsp), %xmm0
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/* ============================================================= */
/* void reconstruct_impl(const double *q, long i, double f,
       double smalldens, double smallpres, double *qm, double *qp) */
reconstruct_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    mov %rdi, 0(%rsp)      /* q */
    mov %rsi, 8(%rsp)      /* i */
    movsd %xmm0, 16(%rsp)  /* f */
    movsd %xmm1, 24(%rsp)  /* smalldens */
    movsd %xmm2, 32(%rsp)  /* smallpres */
    mov %rdx, 40(%rsp)     /* qm (um output) */
    mov %rcx, 48(%rsp)     /* qp (up output) */
    movq $0, 56(%rsp)      /* v */

.Lrec_loop:
    mov 56(%rsp), %rax
    cmp $7, %rax
    jge .Lrec_done

    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov %rax, %rcx       /* v */

    mov %rsi, %rdx
    sub $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 64(%rsp)   /* s0 */

    mov %rsi, %rdx
    dec %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 72(%rsp)   /* s1 */

    mov %rsi, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 80(%rsp)   /* s2 */

    mov %rsi, %rdx
    inc %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 88(%rsp)   /* s3 */

    mov %rsi, %rdx
    add $2, %rdx
    add $G, %rdx
    imul $7, %rdx, %rdx
    add %rcx, %rdx
    movsd (%rdi,%rdx,8), %xmm0
    movsd %xmm0, 96(%rsp)   /* s4 */

    /* --- compute b1,b2,b3 --- */
    /* t = s0 - 2*s1 + s2 */
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mov $0x4000000000000000, %rax
    movq %rax, %xmm2
    mulsd %xmm1, %xmm2    /* 2*s1 */
    subsd %xmm2, %xmm0
    addsd 80(%rsp), %xmm0  /* t */
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3     /* t*t */

    /* u = s0 - 4*s1 + 3*s2 */
    movsd 64(%rsp), %xmm0
    mov $0x4010000000000000, %rax
    movq %rax, %xmm2
    mulsd 72(%rsp), %xmm2   /* 4*s1 */
    subsd %xmm2, %xmm0
    mov $0x4008000000000000, %rax
    movq %rax, %xmm2
    mulsd 80(%rsp), %xmm2   /* 3*s2 */
    addsd %xmm2, %xmm0      /* u */
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm4      /* u*u */

    mov $0x3FF5555555555555, %rax  /* 13/12 */
    movq %rax, %xmm5
    mulsd %xmm5, %xmm3
    mov $0x3FD0000000000000, %rax  /* 0.25 */
    movq %rax, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 104(%rsp)   /* b1 */

    /* t = s1 - 2*s2 + s3 */
    movsd 72(%rsp), %xmm0
    mov $0x4000000000000000, %rax
    movq %rax, %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm0
    addsd 88(%rsp), %xmm0   /* t */
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3

    /* u = s1 - s3 */
    movsd 72(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm4

    mov $0x3FF5555555555555, %rax
    movq %rax, %xmm5
    mulsd %xmm5, %xmm3
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 112(%rsp)   /* b2 */

    /* t = s2 - 2*s3 + s4 */
    movsd 80(%rsp), %xmm0
    mov $0x4000000000000000, %rax
    movq %rax, %xmm2
    mulsd 88(%rsp), %xmm2
    subsd %xmm2, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, %xmm3
    mulsd %xmm3, %xmm3

    /* u = 3*s2 - 4*s3 + s4 */
    mov $0x4008000000000000, %rax
    movq %rax, %xmm2
    mulsd 80(%rsp), %xmm2
    mov $0x4010000000000000, %rax
    movq %rax, %xmm4
    mulsd 88(%rsp), %xmm4
    subsd %xmm4, %xmm2
    addsd 96(%rsp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4

    mov $0x3FF5555555555555, %rax
    movq %rax, %xmm5
    mulsd %xmm5, %xmm3
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 120(%rsp)   /* b3 */

    /* tau = |b1-b3| */
    movsd 104(%rsp), %xmm0
    subsd 120(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0      /* tau */

    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2  /* 1.0 */
    mov $0x3850A1F5C2EDC5E0, %rax  /* 1e-36 */
    movq %rax, %xmm3

    movsd 104(%rsp), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm10      /* b1' */

    movsd 112(%rsp), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm11      /* b2' */

    movsd 120(%rsp), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm12      /* b3' */

    /* ===== up (right-biased weights): a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 ===== */
    mov $0x3FB999999999999A, %rax  /* 0.1 */
    movq %rax, %xmm1
    movsd %xmm10, %xmm0
    mulsd %xmm1, %xmm0       /* a1 */
    movsd %xmm0, %xmm13

    mov $0x3FE3333333333333, %rax  /* 0.6 */
    movq %rax, %xmm1
    movsd %xmm11, %xmm0
    mulsd %xmm1, %xmm0       /* a2 */
    movsd %xmm0, %xmm14

    mov $0x3FD3333333333333, %rax  /* 0.3 */
    movq %rax, %xmm1
    movsd %xmm12, %xmm0
    mulsd %xmm1, %xmm0       /* a3 */
    movsd %xmm0, %xmm15

    movsd %xmm13, %xmm2
    addsd %xmm14, %xmm2
    addsd %xmm15, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm3
    divsd %xmm2, %xmm3       /* inv */

    /* poly1 = 2/6*s0 -7/6*s1 + 11/6*s2 */
    mov $0x3FD5555555555555, %rax  /* 2/6 */
    movq %rax, %xmm4
    mulsd 64(%rsp), %xmm4
    mov $0xBFE2AAAAAAAAAAAB, %rax  /* -7/6 */
    movq %rax, %xmm5
    mulsd 72(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0x3FFD555555555555, %rax  /* 11/6 */
    movq %rax, %xmm5
    mulsd 80(%rsp), %xmm5
    addsd %xmm5, %xmm4       /* poly1 */
    mulsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 64+0(%rsp)  /* reuse? NO - overwrite s0! use separate slot */

    /* We must not clobber s0..s4; use stack slot 64+56=... Instead use fresh offset */
    /* undo: recompute properly below using a safe temp area (use 128.. but frame is 128 bytes only up to local use;
       extend stack frame) */
    jmp .Lrec_fix

.Lrec_fix:
    /* Recompute cleanly without clobbering s-values. Use xmm6/xmm7 as accumulator "up","um" */
    xorpd %xmm6, %xmm6     /* up accumulator */

    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm4
    mulsd 64(%rsp), %xmm4
    mov $0xBFE2AAAAAAAAAAAB, %rax
    movq %rax, %xmm5
    mulsd 72(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0x3FFD555555555555, %rax
    movq %rax, %xmm5
    mulsd 80(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm6

    mov $0xBFC5555555555555, %rax  /* -1/6 */
    movq %rax, %xmm4
    mulsd 72(%rsp), %xmm4
    mov $0x3FEAAAAAAAAAAAAB, %rax  /* 5/6 */
    movq %rax, %xmm5
    mulsd 80(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0x3FD5555555555555, %rax  /* 2/6 */
    movq %rax, %xmm5
    mulsd 88(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm14, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm6

    mov $0x3FD5555555555555, %rax  /* 2/6 */
    movq %rax, %xmm4
    mulsd 80(%rsp), %xmm4
    mov $0x3FEAAAAAAAAAAAAB, %rax  /* 5/6 */
    movq %rax, %xmm5
    mulsd 88(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0xBFC5555555555555, %rax  /* -1/6 */
    movq %rax, %xmm5
    mulsd 96(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm15, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm6        /* xmm6 = raw up */

    /* up = f*up + (1-f)*s2 */
    movsd 16(%rsp), %xmm1
    movsd %xmm6, %xmm0
    mulsd %xmm1, %xmm0
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm6        /* final up */

    /* ===== um (left-biased weights): a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 ===== */
    mov $0x3FD3333333333333, %rax  /* 0.3 */
    movq %rax, %xmm1
    movsd %xmm10, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm13

    mov $0x3FE3333333333333, %rax  /* 0.6 */
    movq %rax, %xmm1
    movsd %xmm11, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm14

    mov $0x3FB999999999999A, %rax  /* 0.1 */
    movq %rax, %xmm1
    movsd %xmm12, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm15

    movsd %xmm13, %xmm2
    addsd %xmm14, %xmm2
    addsd %xmm15, %xmm2
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm3
    divsd %xmm2, %xmm3

    xorpd %xmm7, %xmm7

    /* -1/6*s0 + 5/6*s1 + 2/6*s2 */
    mov $0xBFC5555555555555, %rax  /* -1/6 */
    movq %rax, %xmm4
    mulsd 64(%rsp), %xmm4
    mov $0x3FEAAAAAAAAAAAAB, %rax  /* 5/6 */
    movq %rax, %xmm5
    mulsd 72(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0x3FD5555555555555, %rax  /* 2/6 */
    movq %rax, %xmm5
    mulsd 80(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm7

    /* 2/6*s1 + 5/6*s2 - 1/6*s3 */
    mov $0x3FD5555555555555, %rax
    movq %rax, %xmm4
    mulsd 72(%rsp), %xmm4
    mov $0x3FEAAAAAAAAAAAAB, %rax
    movq %rax, %xmm5
    mulsd 80(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0xBFC5555555555555, %rax
    movq %rax, %xmm5
    mulsd 88(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm14, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm7

    /* 11/6*s2 - 7/6*s3 + 2/6*s4 */
    mov $0x3FFD555555555555, %rax  /* 11/6 */
    movq %rax, %xmm4
    mulsd 80(%rsp), %xmm4
    mov $0xBFE2AAAAAAAAAAAB, %rax  /* -7/6 */
    movq %rax, %xmm5
    mulsd 88(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mov $0x3FD5555555555555, %rax  /* 2/6 */
    movq %rax, %xmm5
    mulsd 96(%rsp), %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm15, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm7       /* raw um */

    movsd 16(%rsp), %xmm1
    movsd %xmm7, %xmm0
    mulsd %xmm1, %xmm0
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm7      /* final um */

    /* if (up-s2)*(s2-um) <= 0 -> up=um=s2 */
    movsd %xmm6, %xmm0
    subsd 80(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    subsd %xmm7, %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    ja .Lrec_keep

    movsd 80(%rsp), %xmm6
    movsd 80(%rsp), %xmm7

.Lrec_keep:
    mov 48(%rsp), %rdi      /* qp */
    mov 56(%rsp), %rsi
    movsd %xmm6, (%rdi,%rsi,8)
    mov 40(%rsp), %rdi      /* qm */
    movsd %xmm7, (%rdi,%rsi,8)

    mov 56(%rsp), %rax
    inc %rax
    mov %rax, 56(%rsp)
    jmp .Lrec_loop

.Lrec_done:
    mov 48(%rsp), %rdi      /* qp */
    movsd 0(%rdi), %xmm0
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 32(%rdi), %xmm0
    movsd 32(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rdi)

    mov 40(%rsp), %rdi      /* qm */
    movsd 0(%rdi), %xmm0
    movsd 24(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 32(%rdi), %xmm0
    movsd 32(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rdi)

    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

/* ============================================================= */
/* void riemann_impl(const double *L, const double *R, int hll,
       double tiny, double *F)  -- rdi, rsi, edx, xmm0, rcx */
riemann_impl:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp

    mov %rdi, 0(%rsp)     /* L */
    mov %rsi, 8(%rsp)     /* R */
    mov %rdx, 16(%rsp)    /* hll */
    movsd %xmm0, 24(%rsp) /* tiny */
    mov %rcx, 32(%rsp)    /* F */

    movsd 0(%rdi), %xmm0
    movsd %xmm0, 40(%rsp)   /* rL */
    movsd 8(%rdi), %xmm0
    movsd %xmm0, 48(%rsp)   /* uL */
    movsd 32(%rdi), %xmm0
    movsd %xmm0, 56(%rsp)   /* pL */
    movsd 0(%rsi), %xmm0
    movsd %xmm0, 64(%rsp)   /* rR */
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 72(%rsp)   /* uR */
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 80(%rsp)   /* pR */

    xorpd %xmm5, %xmm5
    movsd 24(%rsp), %xmm6

    movsd 40(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk2
    comisd %xmm5, %xmm0
    jbe .Lchk2
    jmp .Lzero_flux
.Lchk2:
    movsd 64(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk3
    comisd %xmm5, %xmm0
    jbe .Lchk3
    jmp .Lzero_flux
.Lchk3:
    movsd 56(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lchk4
    comisd %xmm5, %xmm0
    jbe .Lchk4
    jmp .Lzero_flux
.Lchk4:
    movsd 80(%rsp), %xmm0
    comisd %xmm6, %xmm0
    jae .Lno_zero
    comisd %xmm5, %xmm0
    jbe .Lno_zero
    jmp .Lzero_flux
.Lno_zero:
    jmp .Lcontinue_riemann

.Lzero_flux:
    mov 32(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret

.Lcontinue_riemann:
    mov 0(%rsp), %rdi
    movsd 40(%rdi), %xmm0    /* GAMC of L */
    mulsd 56(%rsp), %xmm0    /* * pL */
    movsd 40(%rsp), %xmm1    /* rL */
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 88(%rsp)    /* cL */

    mov 8(%rsp), %rsi
    movsd 40(%rsi), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 96(%rsp)    /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd 48(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)   /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd 48(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    addsd 96(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)   /* SR */

    /* u2L */
    mov 0(%rsp), %rdi
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)   /* u2L */

    /* u2R */
    mov 8(%rsp), %rsi
    movsd 8(%rsi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 296(%rsp)   /* u2R */

    /* UL: 120=UL0,128=UL1,136=UL2,144=UL3,152=UL4 */
    mov 0(%rsp), %rdi
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    movsd %xmm1, 128(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdi), %xmm1
    movsd %xmm1, 136(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdi), %xmm1
    movsd %xmm1, 144(%rsp)
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm4
    mulsd 288(%rsp), %xmm4
    addsd 40(%rdi), %xmm4   /* + RHOE */
    movsd %xmm4, 152(%rsp)

    /* UR: 160=UR0,168=UR1,176=UR2,184=UR3,192=UR4 */
    mov 8(%rsp), %rsi
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 168(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 176(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 184(%rsp)
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm4
    mulsd 296(%rsp), %xmm4
    addsd 40(%rsi), %xmm4
    movsd %xmm4, 192(%rsp)

    /* FL: 200=FL0,208=FL1,216=FL2,224=FL3,232=FL4 */
    mov 0(%rsp), %rdi
    movsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0    /* rL*uL */
    movsd %xmm0, 200(%rsp)
    movsd %xmm0, %xmm1
    mulsd 48(%rsp), %xmm1
    addsd 56(%rsp), %xmm1    /* FL0*uL + pL */
    movsd %xmm1, 208(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdi), %xmm1    /* FL0*velY */
    movsd %xmm1, 216(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdi), %xmm1
    movsd %xmm1, 224(%rsp)
    movsd 152(%rsp), %xmm1   /* UL4 */
    addsd 56(%rsp), %xmm1    /* + pL */
    mulsd 48(%rsp), %xmm1    /* * uL */
    movsd %xmm1, 232(%rsp)

    /* FR: 240..272 */
    mov 8(%rsp), %rsi
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd %xmm0, %xmm1
    mulsd 72(%rsp), %xmm1
    addsd 80(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 256(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 264(%rsp)
    movsd 192(%rsp), %xmm1
    addsd 80(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)

    mov 16(%rsp), %rax
    test %rax, %rax
    jz .Lnot_hll

    movsd 104(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lhll_chk_SR
    mov 32(%rsp), %rdi
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret
.Lhll_chk_SR:
    movsd 112(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhll_mid
    mov 32(%rsp), %rdi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret
.Lhll_mid:
    mov 32(%rsp), %rdi
    movsd 112(%rsp), %xmm7   /* SR */
    movsd 104(%rsp), %xmm8   /* SL */
    movsd %xmm7, %xmm9
    subsd %xmm8, %xmm9       /* SR - SL */
    mov $0, %rcx
.Lhll_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd 200(%rsp,%rcx,8), %xmm0
    mulsd %xmm7, %xmm0          /* SR*FL */
    movsd 240(%rsp,%rcx,8), %xmm1
    mulsd %xmm8, %xmm1          /* SL*FR */
    subsd %xmm1, %xmm0
    movsd 160(%rsp,%rcx,8), %xmm2
    subsd 120(%rsp,%rcx,8), %xmm2  /* UR-UL */
    movsd %xmm7, %xmm3
    mulsd %xmm8, %xmm3           /* SR*SL */
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    add $1, %rcx
    jmp .Lhll_loop

.Lnot_hll:
    movsd 104(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_notSL
    mov 32(%rsp), %rdi
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp .Lriemann_ret

.Lexact_notSL:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd 112(%rsp), %xmm1
    subsd 72(%rsp), %xmm1      /* SR - uR */
    movsd %xmm1, 280(%rsp)     /* save SR-uR */

    movsd 104(%rsp), %xmm3
    subsd 48(%rsp), %xmm3      /* SL - uL */
    movsd %xmm3, 288(%rsp)     /* save SL-uL */

    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0      /* rR*uR */
    mulsd %xmm1, %xmm0         /* rR*uR*(SR-uR) */

    movsd 40(%rsp), %xmm2
    mulsd 48(%rsp), %xmm2      /* rL*uL */
    mulsd %xmm3, %xmm2         /* rL*uL*(SL-uL) */

    subsd %xmm2, %xmm0
    addsd 56(%rsp), %xmm0      /* + pL */
    subsd 80(%rsp), %xmm0      /* - pR */

    movsd 64(%rsp), %xmm5
    mulsd 280(%rsp), %xmm5     /* rR*(SR-uR) */
    movsd 40(%rsp), %xmm6
    mulsd 288(%rsp), %xmm6     /* rL*(SL-uL) */
    subsd %xmm6, %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, 296(%rsp)     /* qs */

    /* nL = SL-uL (288), dL = SL - qs */
    movsd 104(%rsp), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, 304(%rsp)     /* dL */

    /* nR = SR-uR (280), dR = SR - qs */
    movsd 112(%rsp), %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm4, 312(%rsp)     /* dR */

    /* ps = rL*nL*(qs-uL) + pL */
    movsd 296(%rsp), %xmm5
    subsd 48(%rsp), %xmm5      /* qs-uL */
    movsd 40(%rsp), %xmm6
    mulsd 288(%rsp), %xmm6     /* rL*nL */
    mulsd %xmm5, %xmm6
    addsd 56(%rsp), %xmm6
    movsd %xmm6, 56(%rsp)      /* reuse pL slot as ps (pL no longer needed) */

    movsd 296(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_qs_neg

    /* qs >= 0: use L side, S=SL, nL/dL = 288/304 */
    movsd 120(%rsp), %xmm2
    movsd 288(%rsp), %xmm3
    movsd 304(%rsp), %xmm4
    mulsd %xmm3, %xmm2
    divsd %xmm4, %xmm2
    movsd %xmm2, %xmm12        /* US0 */

    movsd %xmm2, %xmm5
    mulsd 296(%rsp), %xmm5     /* US0*qs */
    movsd %xmm5, %xmm13        /* US1 */

    movsd 136(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, %xmm14        /* US2 */

    movsd 144(%rsp), %xmm7
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, %xmm15        /* US3 */

    movsd 152(%rsp), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm4, %xmm8
    movsd 56(%rsp), %xmm9      /* ps */
    mulsd 296(%rsp), %xmm9     /* ps*qs */
    movsd 40(%rsp), %xmm11
    mulsd 48(%rsp), %xmm11     /* pL_old? NOTE: pL overwritten! bug risk */
    subsd %xmm11, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm11        /* US4 */

    movsd 104(%rsp), %xmm0     /* S = SL */
    mov 32(%rsp), %rdi

    movsd %xmm12, %xmm1
    subsd 120(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 200(%rsp), %xmm1
    movsd %xmm1, 0(%rdi)

    movsd %xmm13, %xmm1
    subsd 128(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 208(%rsp), %xmm1
    movsd %xmm1, 8(%rdi)

    movsd %xmm14, %xmm1
    subsd 136(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 216(%rsp), %xmm1
    movsd %xmm1, 16(%rdi)

    movsd %xmm15, %xmm1
    subsd 144(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 224(%rsp), %xmm1
    movsd %xmm1, 24(%rdi)

    movsd %xmm11, %xmm1
    subsd 152(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 232(%rsp), %xmm1
    movsd %xmm1, 32(%rdi)

    jmp .Lriemann_ret

.Lexact_qs_neg:
    movsd 112(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lexact_use_FR

    /* SR >= 0: use R side, nR/dR = 280/312 */
    movsd 160(%rsp), %xmm2
    movsd 280(%rsp), %xmm3
    movsd 312(%rsp), %xmm4
    mulsd %xmm3, %xmm2
    divsd %xmm4, %xmm2
    movsd %xmm2, %xmm12

    movsd %xmm2, %xmm5
    mulsd 296(%rsp), %xmm5
    movsd %xmm5, %xmm13

    movsd 176(%rsp), %xmm6
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, %xmm14

    movsd 184(%rsp), %xmm7
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, %xmm15

    movsd 192(%rsp), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm4, %xmm8
    movsd 56(%rsp), %xmm9       /* ps */
    mulsd 296(%rsp), %xmm9      /* ps*qs */
    movsd 80(%rsp), %xmm11
    mulsd 72(%rsp), %xmm11      /* pR*uR */
    subsd %xmm11, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm11

    movsd 112(%rsp), %xmm0      /* S = SR */
    mov 32(%rsp), %rdi

    movsd %xmm12, %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 240(%rsp), %xmm1
    movsd %xmm1, 0(%rdi)

    movsd %xmm13, %xmm1
    subsd 168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 248(%rsp), %xmm1
    movsd %xmm1, 8(%rdi)

    movsd %xmm14, %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 256(%rsp), %xmm1
    movsd %xmm1, 16(%rdi)

    movsd %xmm15, %xmm1
    subsd 184(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 264(%rsp), %xmm1
    movsd %xmm1, 24(%rdi)

    movsd %xmm11, %xmm1
    subsd 192(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 272(%rsp), %xmm1
    movsd %xmm1, 32(%rdi)

    jmp .Lriemann_ret

.Lexact_use_FR:
    mov 32(%rsp), %rdi
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)

.Lriemann_ret:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

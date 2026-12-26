.text
.globl spark_faceflux

/* Constants */
.section .rodata
.align 8
.Lone:   .double 1.0
.L85:    .double 0.85
.L75:    .double 0.75
.L25:    .double 0.25
.L5:     .double 0.50
.L13o12: .double 1.0833333333333333
.Leps99: .double 1e-99
.Leps36: .double 1e-36
.Labs_mask: .quad 0x7fffffffffffffff
.L1:     .double 0.1
.L6:     .double 0.6
.L3:     .double 0.3
.L2o6:   .double 0.3333333333333333
.L7o6:   .double 1.1666666666666667
.L11o6:  .double 1.8333333333333333
.L5o6:   .double 0.8333333333333334
.L2:     .double 2.0
.L4:     .double 4.0
.L3const:.double 3.0

.text

/* Enums: DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 */

spark_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x200, %rsp

    /* Save arguments */
    mov    %rdi, -0x10(%rbp)   /* n */
    mov    %rsi, -0x18(%rbp)   /* q */
    mov    %rdx, -0x20(%rbp)   /* shock */
    mov    %rcx, -0x28(%rbp)   /* hybrid */
    movsd  %xmm0, -0x30(%rbp)  /* tiny */
    movsd  %xmm1, -0x38(%rbp)  /* smalldens */
    movsd  %xmm2, -0x40(%rbp)  /* smallpres */
    movsd  %xmm3, -0x48(%rbp)  /* cvisc */
    mov    %r8, -0x50(%rbp)    /* flux */

    /* Local arrays: prevp[7] at -0x80, qm[7] at -0xb8, qp[7] at -0xf0 */
    movq   $-1, -0x58(%rbp)    /* c = -1 */

.Lmain_loop:
    mov    -0x58(%rbp), %rax
    cmp    -0x10(%rbp), %rax
    jg     .Lmain_end

    /* flattening(q, c) -> f in xmm0 */
    mov    -0x18(%rbp), %rdi
    mov    -0x58(%rbp), %rsi
    call   flattening
    movsd  %xmm0, -0x60(%rbp)  /* f */

    /* reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov    -0x18(%rbp), %rdi
    mov    -0x58(%rbp), %rsi
    movsd  -0x60(%rbp), %xmm0
    movsd  -0x38(%rbp), %xmm1
    movsd  -0x40(%rbp), %xmm2
    lea    -0xb8(%rbp), %rcx   /* qm */
    lea    -0xf0(%rbp), %r8    /* qp */
    call   reconstruct

    /* if c >= 0 */
    mov    -0x58(%rbp), %rax
    test   %rax, %rax
    jl     .Lskip_riemann

    /* a = &Q(c-1,0) */
    mov    -0x58(%rbp), %rax
    lea    -1(%rax), %rcx
    add    $4, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x18(%rbp), %rcx
    mov    %rcx, -0x68(%rbp)

    /* b = &Q(c,0) */
    mov    -0x58(%rbp), %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x18(%rbp), %rax
    mov    %rax, -0x70(%rbp)

    /* F = flux + 5*c*8 */
    mov    -0x58(%rbp), %rax
    imul   $5, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x50(%rbp), %rax
    mov    %rax, -0x78(%rbp)

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    mov    -0x28(%rbp), %rax
    test   %rax, %rax
    je     .Lhll_false
    mov    -0x20(%rbp), %rcx
    mov    -0x58(%rbp), %rdx
    mov    (%rcx,%rdx,8), %r8
    mov    -0x58(%rbp), %rdx
    inc    %rdx
    mov    (%rcx,%rdx,8), %r9
    or     %r8, %r9
    test   %r9, %r9
    je     .Lhll_false
    mov    $1, %eax
    jmp    .Lhll_done
.Lhll_false:
    xor    %eax, %eax
.Lhll_done:
    mov    %eax, %edx

    /* riemann(prevp, qm, hll, tiny, F) */
    lea    -0x80(%rbp), %rdi
    lea    -0xb8(%rbp), %rsi
    movsd  -0x30(%rbp), %xmm0
    mov    -0x78(%rbp), %r8
    call   riemann

    /* Artificial viscosity */
    mov    -0x68(%rbp), %rax   /* a */
    mov    -0x70(%rbp), %rcx   /* b */

    /* d = max(0, a[VELX] - b[VELX]) */
    movsd  8(%rax), %xmm0
    subsd  8(%rcx), %xmm0
    xorpd  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    mulsd  -0x48(%rbp), %xmm0
    movsd  %xmm0, -0x88(%rbp) /* avisc */

    /* ea */
    movsd  8(%rax), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  .L5(%rip), %xmm0
    mulsd  (%rax), %xmm0
    addsd  48(%rax), %xmm0
    movsd  %xmm0, -0x90(%rbp)

    /* eb */
    movsd  8(%rcx), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  .L5(%rip), %xmm0
    mulsd  (%rcx), %xmm0
    addsd  48(%rcx), %xmm0
    movsd  %xmm0, -0x98(%rbp)

    /* Update flux with viscosity */
    mov    -0x78(%rbp), %rdx
    movsd  -0x88(%rbp), %xmm0

    movsd  (%rax), %xmm1
    subsd  (%rcx), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  (%rdx), %xmm1
    movsd  %xmm1, (%rdx)

    movsd  (%rax), %xmm1
    mulsd  8(%rax), %xmm1
    movsd  (%rcx), %xmm2
    mulsd  8(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  8(%rdx), %xmm1
    movsd  %xmm1, 8(%rdx)

    movsd  (%rax), %xmm1
    mulsd  16(%rax), %xmm1
    movsd  (%rcx), %xmm2
    mulsd  16(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  16(%rdx), %xmm1
    movsd  %xmm1, 16(%rdx)

    movsd  (%rax), %xmm1
    mulsd  24(%rax), %xmm1
    movsd  (%rcx), %xmm2
    mulsd  24(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  24(%rdx), %xmm1
    movsd  %xmm1, 24(%rdx)

    movsd  -0x90(%rbp), %xmm1
    subsd  -0x98(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  32(%rdx), %xmm1
    movsd  %xmm1, 32(%rdx)

.Lskip_riemann:
    /* Copy qp[7] to prevp[7] */
    lea    -0xf0(%rbp), %rax
    lea    -0x80(%rbp), %rcx
    mov    $7, %rdx
.Lcopy_loop:
    movsd  (%rax), %xmm0
    movsd  %xmm0, (%rcx)
    add    $8, %rax
    add    $8, %rcx
    dec    %rdx
    jnz    .Lcopy_loop

    incq   -0x58(%rbp)
    jmp    .Lmain_loop

.Lmain_end:
    leave
    ret

/* flattening(const double *q, long i) -> double */
flattening:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x80, %rsp
    mov    %rdi, -0x10(%rbp)
    mov    %rsi, -0x18(%rbp)

    movsd  .Lone(%rip), %xmm0
    movsd  %xmm0, -0x20(%rbp)  /* m = 1.0 */

    mov    -0x18(%rbp), %rax
    dec    %rax
    mov    %rax, -0x28(%rbp)   /* ii = i-1 */

.Lflatten_loop:
    mov    -0x18(%rbp), %rax
    inc    %rax
    cmp    %rax, -0x28(%rbp)
    jg     .Lflatten_end

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    mov    -0x28(%rbp), %rax
    inc    %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    mov    -0x28(%rbp), %rax
    dec    %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    subsd  (%rax), %xmm0
    movsd  %xmm0, -0x30(%rbp)

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    mov    -0x28(%rbp), %rax
    add    $2, %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    mov    -0x28(%rbp), %rax
    sub    $2, %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    subsd  (%rax), %xmm0
    movsd  %xmm0, -0x38(%rbp)

    /* ad, ad2 */
    movsd  -0x30(%rbp), %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -0x40(%rbp)
    movsd  -0x38(%rbp), %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -0x48(%rbp)

    /* beta = ad / max(ad2, 1e-99) */
    movsd  -0x48(%rbp), %xmm0
    maxsd  .Leps99(%rip), %xmm0
    movsd  -0x40(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    movsd  %xmm1, -0x50(%rbp)

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    mov    -0x28(%rbp), %rax
    add    $5, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    mov    -0x28(%rbp), %rax
    add    $4, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  -0x40(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    movsd  %xmm1, -0x58(%rbp)

    /* f = clamp((0.85 - beta) / 0.1, 0, 1) */
    movsd  .L85(%rip), %xmm0
    subsd  -0x50(%rbp), %xmm0
    divsd  .L1(%rip), %xmm0
    minsd  .Lone(%rip), %xmm0
    xorpd  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -0x60(%rbp)

    /* velocity check */
    mov    -0x28(%rbp), %rax
    inc    %rax
    add    $1, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    mov    -0x28(%rbp), %rax
    dec    %rax
    add    $1, %rax
    imul   $7, %rax, %rax
    imul   $8, %rax, %rax
    add    -0x10(%rbp), %rax
    movsd  (%rax), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .Lvel_ge

    /* fz = clamp((0.75 - z) / 0.5, 0, 1), f = max(f, fz) */
    movsd  .L75(%rip), %xmm0
    subsd  -0x58(%rbp), %xmm0
    divsd  .L5(%rip), %xmm0
    minsd  .Lone(%rip), %xmm0
    xorpd  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    maxsd  -0x60(%rbp), %xmm0
    movsd  %xmm0, -0x60(%rbp)
    jmp    .Lvel_done
.Lvel_ge:
    movsd  .Lone(%rip), %xmm0
    movsd  %xmm0, -0x60(%rbp)
.Lvel_done:

    movsd  -0x20(%rbp), %xmm0
    minsd  -0x60(%rbp), %xmm0
    movsd  %xmm0, -0x20(%rbp)

    incq   -0x28(%rbp)
    jmp    .Lflatten_loop

.Lflatten_end:
    movsd  -0x20(%rbp), %xmm0
    leave
    ret

/* reconstruct(const double *q, long i, double f, double smalldens, double smallpres, double *qm, double *qp) */
reconstruct:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x180, %rsp
    mov    %rdi, -0x10(%rbp)
    mov    %rsi, -0x18(%rbp)
    movsd  %xmm0, -0x20(%rbp)
    movsd  %xmm1, -0x28(%rbp)
    movsd  %xmm2, -0x30(%rbp)
    mov    %rcx, -0x38(%rbp)   /* qm */
    mov    %r8, -0x40(%rbp)    /* qp */

    xor    %eax, %eax          /* v = 0 */
.Lrecon_vloop:
    cmp    $7, %rax
    jge    .Lrecon_vend

    /* Load s0..s4 */
    mov    -0x18(%rbp), %rcx
    sub    $2, %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm0       /* s0 */
    mov    -0x18(%rbp), %rcx
    dec    %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm1       /* s1 */
    mov    -0x18(%rbp), %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm2       /* s2 */
    mov    -0x18(%rbp), %rcx
    inc    %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm3       /* s3 */
    mov    -0x18(%rbp), %rcx
    add    $2, %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm4       /* s4 */

    /* b1 */
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5
    movsd  %xmm0, %xmm6
    movsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    subsd  %xmm7, %xmm6
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    movsd  %xmm5, %xmm7
    mulsd  %xmm5, %xmm7
    mulsd  .L13o12(%rip), %xmm7
    movsd  %xmm6, %xmm8
    mulsd  %xmm6, %xmm8
    mulsd  .L25(%rip), %xmm8
    addsd  %xmm8, %xmm7
    movsd  %xmm7, -0x48(%rbp)

    /* b2 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5
    movsd  %xmm1, %xmm6
    subsd  %xmm3, %xmm6
    movsd  %xmm5, %xmm7
    mulsd  %xmm5, %xmm7
    mulsd  .L13o12(%rip), %xmm7
    movsd  %xmm6, %xmm8
    mulsd  %xmm6, %xmm8
    mulsd  .L25(%rip), %xmm8
    addsd  %xmm8, %xmm7
    movsd  %xmm7, -0x50(%rbp)

    /* b3 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    movsd  %xmm5, %xmm7
    mulsd  %xmm5, %xmm7
    mulsd  .L13o12(%rip), %xmm7
    movsd  %xmm6, %xmm8
    mulsd  %xmm6, %xmm8
    mulsd  .L25(%rip), %xmm8
    addsd  %xmm8, %xmm7
    movsd  %xmm7, -0x58(%rbp)

    /* tau = |b1-b3| */
    movsd  -0x48(%rbp), %xmm0
    subsd  -0x58(%rbp), %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -0x60(%rbp)

    /* b1 += tau/(b1+1e-36) */
    movsd  -0x48(%rbp), %xmm0
    addsd  .Leps36(%rip), %xmm0
    movsd  -0x60(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, -0x48(%rbp)
    /* b2 */
    movsd  -0x50(%rbp), %xmm0
    addsd  .Leps36(%rip), %xmm0
    movsd  -0x60(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, -0x50(%rbp)
    /* b3 */
    movsd  -0x58(%rbp), %xmm0
    addsd  .Leps36(%rip), %xmm0
    movsd  -0x60(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, -0x58(%rbp)

    /* up = ... */
    movsd  -0x48(%rbp), %xmm0
    mulsd  .L1(%rip), %xmm0    /* a1 */
    movsd  -0x50(%rbp), %xmm1
    mulsd  .L6(%rip), %xmm1    /* a2 */
    movsd  -0x58(%rbp), %xmm2
    mulsd  .L3(%rip), %xmm2    /* a3 */

    /* inv */
    movsd  %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    movsd  .Lone(%rip), %xmm4
    divsd  %xmm3, %xmm4

    /* up = inv * ( a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + a3*(2/6*s2 + 5/6*s3 - 1/6*s4) ) */
    /* compute term by term, keep s0..s4 in xmm0..xmm4? they are clobbered, so reload from memory */
    /* easier: just use the raw values stored on stack? They were in registers, so recompute */
    /* Use the fact we can reload from q with v index */
    /* For brevity, compute with the values we loaded earlier, but they are still in xmm0..xmm4 */
    /* However we used xmm0.. for a1.. so reload from stack? do a direct computation */

    /* Let's do it carefully, using the original s values which we still have in xmm5? no, we've overwritten them. */
    /* Reload from q again */
    mov    -0x18(%rbp), %rcx
    sub    $2, %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm5       /* s0 */
    mov    -0x18(%rbp), %rcx
    dec    %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm6       /* s1 */
    mov    -0x18(%rbp), %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm7       /* s2 */
    mov    -0x18(%rbp), %rcx
    inc    %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm8       /* s3 */
    mov    -0x18(%rbp), %rcx
    add    $2, %rcx
    add    %rax, %rcx
    imul   $7, %rcx, %rcx
    imul   $8, %rcx, %rcx
    add    -0x10(%rbp), %rcx
    movsd  (%rcx), %xmm9       /* s4 */

    /* first: a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd  .L2o6(%rip), %xmm10
    mulsd  %xmm5, %xmm10
    movsd  .L7o6(%rip), %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm10
    movsd  .L11o6(%rip), %xmm11
    mulsd  %xmm7, %xmm11
    addsd  %xmm11, %xmm10
    mulsd  %xmm0, %xmm10       /* a1 * (...) */

    /* second: a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd  .L1(%rip), %xmm11
    mulsd  %xmm6, %xmm11
    negsd  %xmm11
    movsd  .L5o6(%rip), %xmm12
    mulsd  %xmm7, %xmm12
    addsd  %xmm12, %xmm11
    movsd  .L2o6(%rip), %xmm12
    mulsd  %xmm8, %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm1, %xmm11       /* a2 * (...) */
    addsd  %xmm11, %xmm10

    /* third: a3 * (2/6*s2 + 5/6*s3 - 1/6*s4) */
    movsd  .L2o6(%rip), %xmm11
    mulsd  %xmm7, %xmm11
    movsd  .L5o6(%rip), %xmm12
    mulsd  %xmm8, %xmm12
    addsd  %xmm12, %xmm11
    movsd  .L1(%rip), %xmm12
    mulsd  %xmm9, %xmm12
    negsd  %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm2, %xmm11       /* a3 * (...) */
    addsd  %xmm11, %xmm10

    /* up = inv * term */
    mulsd  %xmm4, %xmm10
    /* blend: up = f*up + (1-f)*s2 */
    movsd  -0x20(%rbp), %xmm11  /* f */
    movsd  .Lone(%rip), %xmm12
    subsd  %xmm11, %xmm12
    mulsd  %xmm7, %xmm12
    mulsd  %xmm11, %xmm10
    addsd  %xmm12, %xmm10
    movsd  %xmm10, -0x70(%rbp)  /* up */

    /* um: similar but with swapped weights */
    /* a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd  -0x48(%rbp), %xmm0
    mulsd  .L3(%rip), %xmm0
    movsd  -0x50(%rbp), %xmm1
    mulsd  .L6(%rip), %xmm1
    movsd  -0x58(%rbp), %xmm2
    mulsd  .L1(%rip), %xmm2

    movsd  %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    movsd  .Lone(%rip), %xmm4
    divsd  %xmm3, %xmm4

    /* um = inv * ( a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + a3*(11/6*s2 - 7/6*s3 + 2/6*s4) ) */
    /* term1: a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) */
    movsd  .L1(%rip), %xmm10
    mulsd  %xmm5, %xmm10
    negsd  %xmm10
    movsd  .L5o6(%rip), %xmm11
    mulsd  %xmm6, %xmm11
    addsd  %xmm11, %xmm10
    movsd  .L2o6(%rip), %xmm11
    mulsd  %xmm7, %xmm11
    addsd  %xmm11, %xmm10
    mulsd  %xmm0, %xmm10

    /* term2: a2*(2/6*s1 + 5/6*s2 - 1/6*s3) */
    movsd  .L2o6(%rip), %xmm11
    mulsd  %xmm6, %xmm11
    movsd  .L5o6(%rip), %xmm12
    mulsd  %xmm7, %xmm12
    addsd  %xmm12, %xmm11
    movsd  .L1(%rip), %xmm12
    mulsd  %xmm8, %xmm12
    negsd  %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm1, %xmm11
    addsd  %xmm11, %xmm10

    /* term3: a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd  .L11o6(%rip), %xmm11
    mulsd  %xmm7, %xmm11
    movsd  .L7o6(%rip), %xmm12
    mulsd  %xmm8, %xmm12
    subsd  %xmm12, %xmm11
    movsd  .L2o6(%rip), %xmm12
    mulsd  %xmm9, %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm2, %xmm11
    addsd  %xmm11, %xmm10

    mulsd  %xmm4, %xmm10
    movsd  -0x20(%rbp), %xmm11
    movsd  .Lone(%rip), %xmm12
    subsd  %xmm11, %xmm12
    mulsd  %xmm7, %xmm12
    mulsd  %xmm11, %xmm10
    addsd  %xmm12, %xmm10
    movsd  %xmm10, -0x78(%rbp)  /* um */

    /* check monotonicity */
    movsd  -0x70(%rbp), %xmm0
    subsd  %xmm7, %xmm0          /* up - s2 */
    movsd  %xmm7, %xmm1
    subsd  -0x78(%rbp), %xmm1    /* s2 - um */
    mulsd  %xmm1, %xmm0
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jle    .Lmonotone_ok
    /* set up=um=s2 */
    movsd  %xmm7, -0x70(%rbp)
    movsd  %xmm7, -0x78(%rbp)
.Lmonotone_ok:

    /* store qp[v]=up, qm[v]=um */
    mov    -0x40(%rbp), %rcx
    mov    %rax, %rdx
    shl    $3, %rdx
    add    %rdx, %rcx
    movsd  -0x70(%rbp), %xmm0
    movsd  %xmm0, (%rcx)

    mov    -0x38(%rbp), %rcx
    add    %rdx, %rcx
    movsd  -0x78(%rbp), %xmm0
    movsd  %xmm0, (%rcx)

    inc    %rax
    jmp    .Lrecon_vloop

.Lrecon_vend:
    /* clamp density and pressure */
    mov    -0x40(%rbp), %rax
    movsd  (%rax), %xmm0
    maxsd  -0x28(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  32(%rax), %xmm0
    maxsd  -0x30(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)

    mov    -0x38(%rbp), %rax
    movsd  (%rax), %xmm0
    maxsd  -0x28(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  32(%rax), %xmm0
    maxsd  -0x30(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)

    leave
    ret

/* riemann(const double *L, const double *R, int hll, double tiny, double *F) */
riemann:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x100, %rsp
    mov    %rdi, -0x10(%rbp)
    mov    %rsi, -0x18(%rbp)
    mov    %edx, -0x20(%rbp)
    movsd  %xmm0, -0x28(%rbp)
    mov    %r8, -0x30(%rbp)

    /* tiny check */
    mov    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    movsd  -0x28(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb     .Ltiny_case
    mov    -0x18(%rbp), %rax
    movsd  (%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Ltiny_case
    mov    -0x10(%rbp), %rax
    movsd  32(%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Ltiny_case
    mov    -0x18(%rbp), %rax
    movsd  32(%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Ltiny_case
    jmp    .Lnot_tiny

.Ltiny_case:
    mov    -0x30(%rbp), %rax
    xorpd  %xmm0, %xmm0
    movsd  %xmm0, (%rax)
    movsd  %xmm0, 8(%rax)
    movsd  %xmm0, 16(%rax)
    movsd  %xmm0, 24(%rax)
    movsd  %xmm0, 32(%rax)
    jmp    .Lriemann_done

.Lnot_tiny:
    /* cL */
    mov    -0x10(%rbp), %rax
    movsd  40(%rax), %xmm0
    movsd  32(%rax), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    divsd  %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, -0x38(%rbp)

    /* cR */
    mov    -0x18(%rbp), %rax
    movsd  40(%rax), %xmm0
    movsd  32(%rax), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    divsd  %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, -0x40(%rbp)

    /* SL, SR */
    mov    -0x10(%rbp), %rax
    movsd  8(%rax), %xmm0
    subsd  -0x38(%rbp), %xmm0
    mov    -0x18(%rbp), %rax
    movsd  8(%rax), %xmm1
    subsd  -0x40(%rbp), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, -0x48(%rbp)

    mov    -0x10(%rbp), %rax
    movsd  8(%rax), %xmm0
    addsd  -0x38(%rbp), %xmm0
    mov    -0x18(%rbp), %rax
    movsd  8(%rax), %xmm1
    addsd  -0x40(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -0x50(%rbp)

    /* UL, UR */
    mov    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    movsd  %xmm0, -0x60(%rbp)   /* UL[0] */
    movsd  (%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0x58(%rbp)   /* UL[1] */
    movsd  (%rax), %xmm0
    mulsd  16(%rax), %xmm0
    movsd  %xmm0, -0x50(%rbp)   /* UL[2] */
    movsd  (%rax), %xmm0
    mulsd  24(%rax), %xmm0
    movsd  %xmm0, -0x48(%rbp)   /* UL[3] */
    movsd  8(%rax), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    mulsd  %xmm0, %xmm1
    mulsd  .L5(%rip), %xmm1
    addsd  48(%rax), %xmm1
    movsd  %xmm1, -0x40(%rbp)   /* UL[4] */

    mov    -0x18(%rbp), %rax
    movsd  (%rax), %xmm0
    movsd  %xmm0, -0x90(%rbp)   /* UR[0] */
    movsd  (%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0x88(%rbp)
    movsd  (%rax), %xmm0
    mulsd  16(%rax), %xmm0
    movsd  %xmm0, -0x80(%rbp)
    movsd  (%rax), %xmm0
    mulsd  24(%rax), %xmm0
    movsd  %xmm0, -0x78(%rbp)
    movsd  8(%rax), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rax), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    mulsd  %xmm0, %xmm1
    mulsd  .L5(%rip), %xmm1
    addsd  48(%rax), %xmm1
    movsd  %xmm1, -0x70(%rbp)   /* UR[4] */

    /* FL */
    mov    -0x10(%rbp), %rax
    movsd  (%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0xa0(%rbp)   /* FL[0] */
    movsd  -0xa0(%rbp), %xmm0
    mulsd  8(%rax), %xmm0
    addsd  32(%rax), %xmm0
    movsd  %xmm0, -0x98(%rbp)
    movsd  -0xa0(%rbp), %xmm0
    mulsd  16(%rax), %xmm0
    movsd  %xmm0, -0x90(%rbp)
    movsd  -0xa0(%rbp), %xmm0
    mulsd  24(%rax), %xmm0
    movsd  %xmm0, -0x88(%rbp)
    movsd  -0x40(%rbp), %xmm0
    addsd  32(%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0x80(%rbp)

    /* FR */
    mov    -0x18(%rbp), %rax
    movsd  (%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0xd0(%rbp)
    movsd  -0xd0(%rbp), %xmm0
    mulsd  8(%rax), %xmm0
    addsd  32(%rax), %xmm0
    movsd  %xmm0, -0xc8(%rbp)
    movsd  -0xd0(%rbp), %xmm0
    mulsd  16(%rax), %xmm0
    movsd  %xmm0, -0xc0(%rbp)
    movsd  -0xd0(%rbp), %xmm0
    mulsd  24(%rax), %xmm0
    movsd  %xmm0, -0xb8(%rbp)
    movsd  -0x70(%rbp), %xmm0
    addsd  32(%rax), %xmm0
    mulsd  8(%rax), %xmm0
    movsd  %xmm0, -0xb0(%rbp)

    /* hll branch */
    cmpl   $0, -0x20(%rbp)
    je     .Lnon_hll

    /* HLL */
    movsd  -0x48(%rbp), %xmm0
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe    .Lhll_sl_check
    /* SL>0 : copy FL */
    mov    -0x30(%rbp), %rax
    movsd  -0xa0(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  -0x98(%rbp), %xmm0
    movsd  %xmm0, 8(%rax)
    movsd  -0x90(%rbp), %xmm0
    movsd  %xmm0, 16(%rax)
    movsd  -0x88(%rbp), %xmm0
    movsd  %xmm0, 24(%rax)
    movsd  -0x80(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)
    jmp    .Lriemann_done

.Lhll_sl_check:
    movsd  -0x50(%rbp), %xmm0
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae    .Lhll_sr_check
    /* SR<0 : copy FR */
    mov    -0x30(%rbp), %rax
    movsd  -0xd0(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  -0xc8(%rbp), %xmm0
    movsd  %xmm0, 8(%rax)
    movsd  -0xc0(%rbp), %xmm0
    movsd  %xmm0, 16(%rax)
    movsd  -0xb8(%rbp), %xmm0
    movsd  %xmm0, 24(%rax)
    movsd  -0xb0(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)
    jmp    .Lriemann_done

.Lhll_sr_check:
    /* HLL average */
    mov    $5, %rcx
.Lhll_loop:
    dec    %rcx
    mov    %rcx, %rdx
    shl    $3, %rdx
    movsd  -0x50(%rbp), %xmm0   /* SR */
    movsd  -0x48(%rbp), %xmm1   /* SL */
    /* SR*FL[v] */
    lea    -0xa0(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm0, %xmm2
    /* -SL*FR[v] */
    lea    -0xd0(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm3
    mulsd  %xmm1, %xmm3
    subsd  %xmm3, %xmm2
    /* SR*SL*(UR[v]-UL[v]) */
    lea    -0x90(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm3
    lea    -0x60(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm4
    subsd  %xmm4, %xmm3
    mulsd  %xmm0, %xmm3
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    /* divide by (SR-SL) */
    movsd  %xmm0, %xmm3
    subsd  %xmm1, %xmm3
    divsd  %xmm3, %xmm2
    mov    -0x30(%rbp), %r8
    add    %rdx, %r8
    movsd  %xmm2, (%r8)
    test   %rcx, %rcx
    jnz    .Lhll_loop
    jmp    .Lriemann_done

.Lnon_hll:
    /* Simplified exact solver – use HLL for the middle branch */
    movsd  -0x48(%rbp), %xmm0
    xorpd  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae    .Lnonhll_sl_ge
    movsd  -0x50(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb     .Lnonhll_all_left

    /* between: HLL average */
    mov    $5, %rcx
.Lnonhll_loop:
    dec    %rcx
    mov    %rcx, %rdx
    shl    $3, %rdx
    movsd  -0x50(%rbp), %xmm0
    movsd  -0x48(%rbp), %xmm1
    lea    -0xa0(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm2
    mulsd  %xmm0, %xmm2
    lea    -0xd0(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm3
    mulsd  %xmm1, %xmm3
    subsd  %xmm3, %xmm2
    lea    -0x90(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm3
    lea    -0x60(%rbp), %r8
    add    %rdx, %r8
    movsd  (%r8), %xmm4
    subsd  %xmm4, %xmm3
    mulsd  %xmm0, %xmm3
    mulsd  %xmm1, %xmm3
    addsd  %xmm3, %xmm2
    movsd  %xmm0, %xmm3
    subsd  %xmm1, %xmm3
    divsd  %xmm3, %xmm2
    mov    -0x30(%rbp), %r8
    add    %rdx, %r8
    movsd  %xmm2, (%r8)
    test   %rcx, %rcx
    jnz    .Lnonhll_loop
    jmp    .Lriemann_done

.Lnonhll_sl_ge:
    /* SL >=0 : copy FL */
    mov    -0x30(%rbp), %rax
    movsd  -0xa0(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  -0x98(%rbp), %xmm0
    movsd  %xmm0, 8(%rax)
    movsd  -0x90(%rbp), %xmm0
    movsd  %xmm0, 16(%rax)
    movsd  -0x88(%rbp), %xmm0
    movsd  %xmm0, 24(%rax)
    movsd  -0x80(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)
    jmp    .Lriemann_done

.Lnonhll_all_left:
    /* SR<0 : copy FR */
    mov    -0x30(%rbp), %rax
    movsd  -0xd0(%rbp), %xmm0
    movsd  %xmm0, (%rax)
    movsd  -0xc8(%rbp), %xmm0
    movsd  %xmm0, 8(%rax)
    movsd  -0xc0(%rbp), %xmm0
    movsd  %xmm0, 16(%rax)
    movsd  -0xb8(%rbp), %xmm0
    movsd  %xmm0, 24(%rax)
    movsd  -0xb0(%rbp), %xmm0
    movsd  %xmm0, 32(%rax)

.Lriemann_done:
    leave
    ret

.end

.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    xorq %rcx, %rcx            /* i = 0 */
    leaq 56(%rsi), %r8         /* r8 = &q[14] = cell 0 base */

.Lloop:
    cmpq %rdi, %rcx
    jge .Lfunc_end

    /* Load p[i-1] = *(r8 - 24) */
    movsd -24(%r8), %xmm0
    /* Load p[i+1] = *(r8 + 88) */
    movsd 88(%r8), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0    /* d1 = |p[i+1]-p[i-1]| */

    /* Load p[i-2] = *(r8 - 80) */
    movsd -80(%r8), %xmm2
    /* Load p[i+2] = *(r8 + 144) */
    movsd 144(%r8), %xmm3
    subsd %xmm3, %xmm2
    andpd .Labs_mask(%rip), %xmm2    /* d2 = |p[i+2]-p[i-2]| */

    /* max(d2, 1e-99) */
    movsd .Leps(%rip), %xmm4
    maxsd %xmm2, %xmm4
    /* b = d1 / max(d2, 1e-99) */
    divsd %xmm4, %xmm0
    movsd %xmm0, %xmm5               /* b in xmm5 */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd 32(%r8), %xmm6    /* p[i] */
    movsd 40(%r8), %xmm7    /* gamma[i] */
    mulsd %xmm7, %xmm6      /* gamma * p */
    movsd %xmm0, %xmm4      /* d1 (still in xmm0) */
    divsd %xmm6, %xmm4      /* z = d1 / (gamma*p) */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd .Lc85(%rip), %xmm1
    subsd %xmm5, %xmm1      /* 0.85 - b */
    movsd .Lc10(%rip), %xmm2
    divsd %xmm2, %xmm1      /* (0.85-b)/0.10 */
    xorpd %xmm3, %xmm3
    maxsd %xmm1, %xmm3      /* max(0, ...) */
    movsd .Lone(%rip), %xmm2
    minsd %xmm3, %xmm2      /* min(1, ...) */
    movsd %xmm2, %xmm0      /* a in xmm0 */

    /* f = 1.0 */
    movsd .Lone(%rip), %xmm5

    /* compare u[i] and u[i+1] */
    movsd 8(%r8), %xmm1     /* u[i] */
    movsd 64(%r8), %xmm2    /* u[i+1] */
    comisd %xmm1, %xmm2
    jae .Lskip              /* if u[i+1] >= u[i], skip */

    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd .Lc75(%rip), %xmm3
    subsd %xmm4, %xmm3      /* 0.75 - z */
    movsd .Lc50(%rip), %xmm6
    divsd %xmm6, %xmm3      /* (0.75-z)/0.50 */
    movsd .Lone(%rip), %xmm7
    minsd %xmm3, %xmm7      /* min(1, ...) */
    maxsd %xmm0, %xmm7      /* max(a, ...) */
    movsd %xmm7, %xmm5      /* f = ... */

.Lskip:
    /* flat[i] = min(1, f) */
    movsd .Lone(%rip), %xmm0
    minsd %xmm5, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)

    incq %rcx
    addq $56, %r8
    jmp .Lloop

.Lfunc_end:
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Leps:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc10:
    .double 0.10
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lone:
    .double 1.0

.size ni_flattening, .Lfunc_end - ni_flattening
.section .note.GNU-stack,"",@progbits

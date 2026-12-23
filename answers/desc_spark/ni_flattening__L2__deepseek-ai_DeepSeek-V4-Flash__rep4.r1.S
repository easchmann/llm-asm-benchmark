/* ni_flattening.S */
.globl ni_flattening

/* 
   void ni_flattening(long n, const double *q, double *flat)
   rdi = n
   rsi = q
   rdx = flat
*/

ni_flattening:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq %rdi, %r12          /* r12 = n */
    xorl %ebx, %ebx          /* i = 0 */
loop_i:
    cmpq %r12, %rbx
    jge  done

    /* Access indices: we need q[7*i + v] for cell i (where cell 0 starts at q[0]) */
    /* Cell i:   base = 7*i doubles */
    /* Cell i-1: base - 7 doubles */
    /* Cell i+1: base + 7 doubles */
    /* Cell i-2: base - 14 doubles */
    /* Cell i+2: base + 14 doubles */
    /* p (pressure) is offset 4 within cell */
    /* u (x-velocity) is offset 1 within cell */
    /* gamma is offset 5 within cell */

    movq %rbx, %rax
    imulq $7, %rax, %rax     /* rax = 7*i */
    leaq (%rsi,%rax,8), %r10 /* r10 = &q[7*i] (cell i) */

    /* Compute Delta p_i = |p_{i+1} - p_{i-1}| */
    movsd -24(%r10), %xmm0   /* p_{i-1} : base-(7-4) doubles? Let's recalc */
    /* Cell i-1 start = base - 7 doubles, +4 for pressure => base - 3 doubles = -24 bytes */
    /* Actually: base is in bytes. Cell i-1 starts at base - 56 bytes. Offset 4 doubles = 32 bytes */
    /* So p_{i-1} = base - 56 + 32 = base - 24 bytes */
    movsd -24(%r10), %xmm0   /* p_{i-1} */
    movsd  88(%r10), %xmm1   /* p_{i+1} : base + 56 + 32 = base + 88 */
    subsd %xmm0, %xmm1
    andpd  .Labsmask(%rip), %xmm1  /* |p_{i+1} - p_{i-1}| */
    movsd %xmm1, -24(%rsp)   /* store dp_i */

    /* Compute denominator: max(eta, |p_{i+2} - p_{i-2}|) */
    /* p_{i+2} = base + 14*8 + 32 = base + 112 + 32 = base + 144 */
    /* p_{i-2} = base - 14*8 + 32 = base - 112 + 32 = base - 80 */
    movsd  144(%r10), %xmm0  /* p_{i+2} */
    movsd  -80(%r10), %xmm2  /* p_{i-2} */
    subsd %xmm2, %xmm0
    andpd  .Labsmask(%rip), %xmm0 /* |p_{i+2} - p_{i-2}| */
    movsd  .Leta(%rip), %xmm2 /* eta = 1e-99 */
    maxsd %xmm2, %xmm0        /* max(eta, abs(...)) */
    
    /* b_i = dp / denominator */
    movsd -24(%rsp), %xmm1
    divsd %xmm0, %xmm1        /* b_i in xmm1 */
    movsd %xmm1, -16(%rsp)   /* store b_i */

    /* Compute Z_i = dp / (gamma_i * p_i) */
    movsd  32(%r10), %xmm2   /* p_i : offset 4 doubles = 32 bytes */
    movsd  40(%r10), %xmm3   /* gamma_i : offset 5 doubles = 40 bytes */
    mulsd %xmm3, %xmm2        /* gamma_i * p_i */
    movsd %xmm2, -8(%rsp)    /* store product for later */
    movsd -24(%rsp), %xmm0
    divsd %xmm2, %xmm0        /* Z_i = dp / (gamma*p) */
    movsd %xmm0, -32(%rsp)   /* store Z_i */

    /* a_i = max(0, min(1, (0.85 - b_i)/(0.85-0.75))) */
    movsd .Lc85(%rip), %xmm0
    subsd %xmm1, %xmm0        /* 0.85 - b_i */
    movsd .Linv10(%rip), %xmm1 /* 10.0 */
    mulsd %xmm1, %xmm0        /* (0.85 - b_i) * 10 = (0.85 - b_i)/0.1 */
    xorpd %xmm2, %xmm2
    maxsd %xmm0, %xmm2        /* max(0, x) */
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2        /* min(1, max(0,x)) -> a_i */

    /* Check u_{i+1} < u_i */
    movsd  8(%r10), %xmm3    /* u_i : offset 1 double = 8 bytes */
    movsd  64(%r10), %xmm4    /* u_{i+1} : base + 56 + 8 = base + 64 */
    ucomisd %xmm3, %xmm4      /* compare u_{i+1} with u_i */
    jae     no_need_cond      /* if u_{i+1} >= u_i, f_i = 1 */

    /* u_{i+1} < u_i, compute min(1, (0.75 - Z_i)/0.5) */
    movsd .Lc75(%rip), %xmm0
    subsd -32(%rsp), %xmm0    /* 0.75 - Z_i */
    movsd .Linv5(%rip), %xmm1 /* 2.0 */
    mulsd %xmm1, %xmm0        /* (0.75 - Z_i)*2 = (0.75 - Z_i)/0.5 */
    xorpd %xmm1, %xmm1
    maxsd %xmm0, %xmm1        /* max(0, x) */
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm1        /* min(1, ...) */
    maxsd %xmm2, %xmm1        /* max(a_i, second_term) -> f_i */
    jmp store_flat

no_need_cond:
    movsd .Lone(%rip), %xmm1  /* f_i = 1 */

store_flat:
    /* store f_i to flat[i] */
    movq %rbx, %rax
    movsd %xmm1, (%rdx,%rax,8)

    incq %rbx
    jmp loop_i

done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x0   /* absolute value mask for double */
.Leta:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Linv10:
    .double 10.0
.Linv5:
    .double 2.0
.Lone:
    .double 1.0

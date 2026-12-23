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

    /* We'll process n cells, but we need q up to index n+1+1 = n+2 (for cell n+1)
       because we read p_{i+2} for i = n-1 → p_{n+1}. So require n>=1, no extra loop. */
    movq %rdi, %r12          /* r12 = n */
    xorl %ebx, %ebx          /* i = 0 */
loop_i:
    cmpq %r12, %rbx
    jge  done

    /* i in rbx, 0 <= i < n */
    /* Access indices: we need q[7*(i-2+2)+v] = q[7*i + v] for cell i-2? Wait: 
       q indexed 0..7*(n+4)-1. Cells numbered -2..n+1.
       cell i -> offset 7*(i+2) in q.
       We need p_{i-1}, p_{i+1}, p_{i-2}, p_{i+2} and q_i (for gamma).
       So compute offsets:
       cell i   : base = 7*(i+2)
       cell i-1 : base - 7
       cell i+1 : base + 7
       cell i-2 : base - 14
       cell i+2 : base + 14
    */

    movq %rbx, %rax
    leaq (,%rax,7), %rax     /* rax = 7*i */
    leaq (%rsi,%rax,8), %r10 /* r10 = &q[7*i] (cell i) */

    /* load p_{i-1}, p_{i+1}, p_{i-2}, p_{i+2}, p_i, gamma_i */
    /* p is offset 4 in cell (0=density,1=vx,2=vy,3=vz,4=pressure,5=gamma,6=energy) */
    movsd -20(%r10), %xmm0   /* p_{i-1} : offset 4 -> base -7 -> -28 bytes ? wait 7 doubles = 56 bytes,
                                offset 4*8=32 from cell start. In double units: cell i-1 starts at base-7,
                                so +4 -> base-7+4 = base-3 doubles => -3*8=-24 bytes from base? Let's be careful:
                                base = &q[7*i] (double*). Cell i-1 start = base - 7 (doubles), so p = base - 7 + 4 = base - 3 doubles => -24 bytes.
                                So p_{i-1} = *(base - 3) 
                                p_{i+1} = *(base + 11) (7+4)
                                p_{i-2} = *(base - 10) (14+4 -> -14+4=-10)
                                p_{i+2} = *(base + 18) (14+4)
                                p_i = *(base+4)
                                gamma_i = *(base+5)
                                u_{i} = *(base+1) (x-velocity)
                                u_{i+1} = *(base+8) (1+7)
    */

    movsd -24(%r10), %xmm0   /* p_{i-1} */
    movsd  32(%r10), %xmm1   /* p_{i+1} */
    subsd %xmm0, %xmm1       /* p_{i+1} - p_{i-1} */
    andpd  .Labsmask(%rip), %xmm1  /* absolute value -> Delta p_i */
    movsd %xmm1, -24(%rsp)   /* store dp */

    /* compute numerator dp = |p_{i+1}-p_{i-1}| already */
    /* compute denominator: |p_{i+2} - p_{i-2}| */
    movsd  40(%r10), %xmm0   /* p_{i+2} : offset 4+14=18 doubles -> 18*8=144 bytes = 40(%r10) relative? xmm0 = q[7i+18] */
    /* wait: base + 18 doubles -> 18*8=144 => movsd 144(%r10) but aligned to 8, so 144. */
    /* Use direct offsets: base+18*8 = base+144, but syntax: use 144(%r10) */
    movsd  144(%r10), %xmm0  
    movsd  -80(%r10), %xmm2  /* p_{i-2} : base-10 doubles -> -80 bytes */
    subsd %xmm2, %xmm0
    andpd  .Labsmask(%rip), %xmm0 /* |p_{i+2}-p_{i-2}| */
    movsd  .Leta(%rip), %xmm2 /* eta = 1e-99 */
    maxsd %xmm2, %xmm0        /* max(eta, abs(...)) */
    /* b_i = dp / denom */
    movsd -24(%rsp), %xmm1
    divsd %xmm0, %xmm1        /* b_i */
    /* store b_i for later */

    /* compute Z_i = dp / (gamma_i * p_i) */
    movsd  32(%r10), %xmm2   /* p_i : offset 4 doubles = 32 bytes */
    movsd  40(%r10), %xmm3   /* gamma_i : offset 5 doubles = 40 bytes */
    /* note: gamma is >1, p positive, no division by zero */
    mulsd %xmm3, %xmm2        /* gamma_i * p_i */
    movsd -24(%rsp), %xmm0
    divsd %xmm2, %xmm0        /* Z_i */
    /* store Z_i */
    movsd %xmm0, -16(%rsp)   /* temp Z */

    /* a_i = max(0, min(1, (0.85 - b_i)/(0.85-0.75))) = max(0,min(1,(0.85 - b_i)/0.1)) */
    movsd .Lc85(%rip), %xmm0
    subsd %xmm1, %xmm0        /* 0.85 - b_i */
    mulsd .Linv10(%rip), %xmm0 /* divide by 0.1 = *10 */
    /* clamp to [0,1] */
    xorpd %xmm1, %xmm1
    maxsd %xmm0, %xmm1        /* max(0,x) */
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm1        /* min(1, ...) -> a_i */

    /* f_i = max(a_i, min(1, (0.75 - Z_i)/(0.75-0.25))) if u_{i+1} < u_i else 1 */
    /* compare u_{i+1} < u_i */
    movsd  8(%r10), %xmm3    /* u_i = vx offset 1 = 8 bytes */
    movsd  64(%r10), %xmm4    /* u_{i+1} = offset 8 doubles = 64 bytes */
    ucomisd %xmm3, %xmm4      /* compare u_{i+1} with u_i: set flags */
    jae     no_need_cond      /* if u_{i+1} >= u_i, skip conditional part -> f=1 */

    /* u_{i+1} < u_i */
    movsd .Lc75(%rip), %xmm0
    subsd -16(%rsp), %xmm0    /* 0.75 - Z_i */
    mulsd .Linv5(%rip), %xmm0 /* divide by 0.5 = *2 */
    xorpd %xmm2, %xmm2
    maxsd %xmm0, %xmm2        /* max(0,x) */
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2        /* min(1,...) -> second term */
    maxsd %xmm1, %xmm2        /* max(a_i, second) -> f_i */
    jmp store_flat

no_need_cond:
    movsd .Lone(%rip), %xmm2  /* f_i = 1 */

store_flat:
    /* store f_i to flat[i] */
    movq %rbx, %rax
    movsd %xmm2, (%rdx,%rax,8)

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

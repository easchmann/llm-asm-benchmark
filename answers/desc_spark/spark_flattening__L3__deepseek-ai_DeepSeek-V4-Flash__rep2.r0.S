/* spark_flattening.S */
.globl spark_flattening

/* 
   void spark_flattening(long n, const double *q, double *flat)
   - n in %rdi
   - q in %rsi
   - flat in %rdx
*/

.text
spark_flattening:
    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* n -> r12, q -> r13, flat -> r14 */
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14

    /* Loop over i = 0 .. n-1 */
    xorl %r15d, %r15d           /* i = 0 */
loop_i:
    cmpq %r12, %r15
    jge .L_done

    /* For cell i, we look at j = i-1, i, i+1 */
    /* We'll compute three values and take min */

    /* Start with min_val = +infinity */
    movsd .L_dbl_max(%rip), %xmm7   /* xmm7 = DBL_MAX */
    /* But we can just use a large constant here (1e300) */

    /* For each j in {i-1, i, i+1} compute value */
    /* We'll iterate offset t from -1 to 1 */
    movl $-1, %ebx
loop_j:
    /* j = i + t */
    movq %r15, %rax
    addq %rbx, %rax          /* %rax = j */

    /* We need j-1, j, j+1, j-2, j+2 for pressure etc */
    /* First, compute d = |p[j+1] - p[j-1]| */
    /* p[k] = q[7*(k+3)+4] */
    /* Since q structure: index = 7*(cell+3)+4, cell can be negative. So address = q + 8*(7*(cell+3)+4) */
    /* We'll compute offsets */

    /* p[j+1] */
    movq %rax, %rcx
    addq $1, %rcx            /* j+1 */
    addq $3, %rcx            /* +3 -> index in q terms */
    imulq $7, %rcx, %rcx
    addq $4, %rcx            /* +4 for pressure */
    movsd (%r13,%rcx,8), %xmm0   /* p[j+1] */

    /* p[j-1] */
    movq %rax, %rcx
    subq $1, %rcx            /* j-1 */
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm1   /* p[j-1] */

    /* d = fabs(p[j+1] - p[j-1]) */
    subsd %xmm1, %xmm0
    andpd .L_abs_mask(%rip), %xmm0   /* xmm0 = |p[j+1]-p[j-1]| */

    /* beta = d / max(|p[j+2]-p[j-2]|, 1e-99) */
    /* Compute p[j+2] */
    movq %rax, %rcx
    addq $2, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm1   /* p[j+2] */

    /* p[j-2] */
    movq %rax, %rcx
    subq $2, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm2   /* p[j-2] */

    subsd %xmm2, %xmm1
    andpd .L_abs_mask(%rip), %xmm1   /* |p[j+2]-p[j-2]| */

    /* max(denom, 1e-99) */
    movsd .L_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1

    /* beta = d / denom */
    divsd %xmm1, %xmm0          /* xmm0 = beta */

    /* z = d / (gamma * p[j]) */
    /* compute gamma * p[j] */
    /* p[j] */
    movq %rax, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm2   /* p[j] */

    /* gamma[j] at index 7*(j+3)+5 */
    movq %rax, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $5, %rcx
    movsd (%r13,%rcx,8), %xmm3   /* gamma */

    mulsd %xmm3, %xmm2           /* gamma * p[j] */
    /* z = d / that */
    movapd %xmm0, %xmm4          /* save d also in xmm4, we still need it? actually d = xmm0 before we change it? */
    /* but we already have beta in xmm0; we need d again for z. Let's recompute d or keep copy */
    /* We'll use xmm4 as temporary for d (copy), because we'll overwrite xmm0 later */
    /* Actually we can recompute d later if needed, but easier: div by gamma*p[j] now with xmm4? */
    /* Let's keep original d in xmm5 early */
    /* Better: compute z now before we overwrite xmm0 */
    divsd %xmm2, %xmm0           /* now xmm0 = z */
    movapd %xmm0, %xmm4          /* save z in xmm4 */
    /* Beta is not needed if u[j+1] >= u[j-1]? Actually we need both, so we compute both */

    /* We lost beta, so recompute it or store. Let's store beta in xmm5 */
    /* We'll recompute beta below perhaps, but easier: in this code we can recompute from d and denom if we store d */
    /* Let's store d in xmm6 from start */
    /* Actually let's restructure: */
    /* We'll do computation again for beta and z, but using stored d, denom, etc. But let's just recompute d now. */
    /* Instead of recompute, we can store d in a stack slot? But simpler: recompute d quickly */
    /* But it's cheap to recompute: p[j+1]-p[j-1] again */
    /* We'll just redo those two loads. For clarity, we will recompute. */

    /* Recompute d for beta */
    movq %rax, %rcx
    addq $1, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm0   /* p[j+1] */
    movq %rax, %rcx
    subq $1, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm1   /* p[j-1] */
    subsd %xmm1, %xmm0
    andpd .L_abs_mask(%rip), %xmm0   /* d */

    /* denom again */
    movq %rax, %rcx
    addq $2, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm1
    movq %rax, %rcx
    subq $2, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd (%r13,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
    andpd .L_abs_mask(%rip), %xmm1
    movsd .L_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1

    /* beta = d / denom */
    divsd %xmm1, %xmm0          /* xmm0 = beta */

    /* store beta in xmm5, z in xmm4 (already) */
    movapd %xmm0, %xmm5

    /* Now check x-velocity condition: u[j+1] < u[j-1] ? */
    /* u[k] = q[7*(k+3)+1] */
    /* u[j+1] */
    movq %rax, %rcx
    addq $1, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $1, %rcx
    movsd (%r13,%rcx,8), %xmm0   /* u[j+1] */
    /* u[j-1] */
    movq %rax, %rcx
    subq $1, %rcx
    addq $3, %rcx
    imulq $7, %rcx, %rcx
    addq $1, %rcx
    movsd (%r13,%rcx,8), %xmm1   /* u[j-1] */
    comisd %xmm1, %xmm0          /* compare u[j+1] (xmm0) with u[j-1] (xmm1) */
    jae .L_val_one              /* if u[j+1] >= u[j-1], value = 1 */

    /* else compute clip */
    /* term1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
    movsd .L_085(%rip), %xmm0   /* 0.85 */
    subsd %xmm5, %xmm0          /* 0.85 - beta */
    movsd .L_010(%rip), %xmm1   /* 0.10 */
    divsd %xmm1, %xmm0          /* (0.85-beta)/0.10 */
    /* clamp to [0,1] */
    movsd .L_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd .L_one(%rip), %xmm1
    minsd %xmm1, %xmm0          /* term1 in xmm0 */

    /* term2 = max(0, (0.75 - z) / (0.75 - 0.25)) capped at 1 = clamp((0.75-z)/0.5, 0, 1) */
    movsd .L_075(%rip), %xmm1
    subsd %xmm4, %xmm1          /* 0.75 - z */
    movsd .L_050(%rip), %xmm2
    divsd %xmm2, %xmm1          /* (0.75-z)/0.5 */
    /* clamp */
    movsd .L_zero(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd .L_one(%rip), %xmm2
    minsd %xmm2, %xmm1          /* term2 in xmm1 */

    /* value = max(term1, term2) */
    maxsd %xmm1, %xmm0
    jmp .L_have_val

.L_val_one:
    movsd .L_one(%rip), %xmm0   /* value = 1 */

.L_have_val:
    /* Now update min_val in xmm7 */
    minsd %xmm0, %xmm7

    /* Next j */
    incl %ebx
    cmpl $1, %ebx
    jle loop_j

    /* Store min_val to flat[i] */
    movsd %xmm7, (%r14,%r15,8)

    /* Next i */
    incq %r15
    jmp loop_i

.L_done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.L_1em99:
    .double 1e-99
.L_085:
    .double 0.85
.L_075:
    .double 0.75
.L_050:
    .double 0.50
.L_010:
    .double 0.10
.L_zero:
    .double 0.0
.L_one:
    .double 1.0
.L_dbl_max:
    .double 1e300

.section .note.GNU-stack,"",@progbits

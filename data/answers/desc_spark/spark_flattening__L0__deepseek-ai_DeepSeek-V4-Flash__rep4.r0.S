/* spark_flattening.S */
.globl spark_flattening

.text

spark_flattening:
    pushq %rbp
    movq %rsp, %rbp

    /* rdi=n, rsi=q, rdx=flat */
    xorq %r8, %r8                    /* i = 0 */

.L_i_loop:
    cmpq %rdi, %r8
    jge .L_done

    movsd .L_one(%rip), %xmm14      /* m = 1.0 */

    /* ii from i-1 to i+1 */
    movq %r8, %r9
    subq $1, %r9                    /* ii = i-1 */
    movq %r8, %r10
    addq $1, %r10                   /* i+1 (limit) */

.L_ii_loop:
    cmpq %r10, %r9
    jg .L_flat_store

    /* Address calculations:
       q + 7*(ii+3)*8  = q + 56*(ii+3)
       r11 = base ptr for cell ii */
    leaq 3(%r9), %r11
    imulq $56, %r11, %r11
    addq %rsi, %r11

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    leaq 4(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    movsd 32(%r12), %xmm0
    leaq 2(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    subsd 32(%r12), %xmm0          /* dp in xmm0 */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    leaq 5(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    movsd 32(%r12), %xmm1
    leaq 1(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    subsd 32(%r12), %xmm1          /* dp2 */

    /* ad = |dp| */
    movapd %xmm0, %xmm2
    andpd .L_abs_mask(%rip), %xmm2

    /* ad2 = |dp2| */
    movapd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3

    /* beta = ad / max(ad2, 1e-99) */
    movsd .L_1e_99(%rip), %xmm4
    maxsd %xmm4, %xmm3             /* max */
    divsd %xmm3, %xmm2             /* beta in xmm2 */

    /* z = ad / (gamma * pressure) */
    movsd 40(%r11), %xmm3          /* gamma */
    mulsd 32(%r11), %xmm3          /* gamma*P */
    movapd %xmm2, %xmm5            /* save beta for later */
    /* compute z = ad / (gamma*P) */
    movapd %xmm2, %xmm6            /* copy ad */
    divsd %xmm3, %xmm6             /* z */

    /* f = (0.85 - beta) / 0.10 */
    movsd .L_085(%rip), %xmm0
    subsd %xmm5, %xmm0            /* 0.85 - beta */
    divsd .L_010(%rip), %xmm0     /* f */
    movsd .L_one(%rip), %xmm1
    minsd %xmm1, %xmm0            /* f = min(f,1.0) */
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0            /* f = max(f,0.0) */

    /* check Q(ii+1,VELX) < Q(ii-1,VELX) */
    leaq 4(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    movsd 8(%r12), %xmm1          /* Q(ii+1,VELX) */
    leaq 2(%r9), %r12
    imulq $56, %r12, %r12
    addq %rsi, %r12
    movsd 8(%r12), %xmm2          /* Q(ii-1,VELX) */
    ucomisd %xmm2, %xmm1
    jae .L_else_branch

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) */
    /* fz = (0.75 - z)/(0.75 - 0.25) = (0.75 - z)/0.5 */
    movsd .L_075(%rip), %xmm3
    subsd %xmm6, %xmm3           /* 0.75 - z */
    divsd .L_05(%rip), %xmm3     /* fz */
    movsd .L_one(%rip), %xmm4
    minsd %xmm4, %xmm3           /* min(fz,1) */
    /* f = max(f, fz) */
    maxsd %xmm3, %xmm0
    jmp .L_after_if

.L_else_branch:
    movsd .L_one(%rip), %xmm0    /* f = 1.0 */

.L_after_if:
    /* m = min(m, f) */
    minsd %xmm0, %xmm14

    /* next ii */
    incq %r9
    jmp .L_ii_loop

.L_flat_store:
    /* store m to flat[i] */
    movsd %xmm14, (%rdx, %r8, 8)
    incq %r8
    jmp .L_i_loop

.L_done:
    popq %rbp
    ret

.section .rodata
.L_one:      .double 1.0
.L_1e_99:    .double 1e-99
.L_085:      .double 0.85
.L_075:      .double 0.75
.L_05:       .double 0.5
.L_010:      .double 0.10
.L_abs_mask: .quad 0x7fffffffffffffff, 0

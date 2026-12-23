/* spark_flattening.S */
.globl spark_flattening

.text
spark_flattening:
    /* Save callee-saved registers */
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

    /* Start with min_val = +infinity */
    movsd .L_dbl_max(%rip), %xmm7

    /* For each j in {i-1, i, i+1} */
    movl $-1, %ebx
loop_j:
    /* j = i + t */
    movq %r15, %rax
    addq %rbx, %rax          /* %rax = j */

    /* Compute d = |p[j+1] - p[j-1]| */
    /* p[k] = q[7*(k+3)+4] */
    /* Get p[j+1] */
    leaq 1(%rax), %rcx       /* j+1 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 4(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm0   /* p[j+1] */
    
    /* Get p[j-1] */
    leaq -1(%rax), %rcx      /* j-1 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 4(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm1   /* p[j-1] */
    
    subsd %xmm1, %xmm0
    andpd .L_abs_mask(%rip), %xmm0   /* xmm0 = d */

    /* Save d for later use */
    movapd %xmm0, %xmm6

    /* Compute denom = max(|p[j+2]-p[j-2]|, 1e-99) */
    /* p[j+2] */
    leaq 2(%rax), %rcx       /* j+2 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 4(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm1   /* p[j+2] */
    
    /* p[j-2] */
    leaq -2(%rax), %rcx      /* j-2 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 4(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm2   /* p[j-2] */
    
    subsd %xmm2, %xmm1
    andpd .L_abs_mask(%rip), %xmm1   /* |p[j+2]-p[j-2]| */
    
    movsd .L_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1

    /* beta = d / denom */
    movapd %xmm0, %xmm5      /* save d */
    divsd %xmm1, %xmm0       /* xmm0 = beta */
    movapd %xmm0, %xmm8      /* save beta */

    /* Compute gamma * p[j] */
    /* p[j] */
    leaq 3(%rax), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 4(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm2   /* p[j] */
    
    /* gamma[j] at index 7*(j+3)+5 */
    leaq 3(%rax), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 5(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm3   /* gamma */
    
    mulsd %xmm3, %xmm2           /* gamma * p[j] */
    
    /* z = d / (gamma * p[j]) */
    movapd %xmm6, %xmm0      /* restore d */
    divsd %xmm2, %xmm0       /* xmm0 = z */
    movapd %xmm0, %xmm9      /* save z */

    /* Check x-velocity condition: u[j+1] < u[j-1] ? */
    /* u[k] = q[7*(k+3)+1] */
    /* u[j+1] */
    leaq 1(%rax), %rcx       /* j+1 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 1(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm0   /* u[j+1] */
    
    /* u[j-1] */
    leaq -1(%rax), %rcx      /* j-1 */
    leaq 3(%rcx), %rcx       /* +3 */
    imulq $7, %rcx, %rcx
    leaq 1(%rcx), %rcx
    movsd (%r13,%rcx,8), %xmm1   /* u[j-1] */
    
    comisd %xmm1, %xmm0          /* compare u[j+1] (xmm0) with u[j-1] (xmm1) */
    jae .L_val_one              /* if u[j+1] >= u[j-1], value = 1 */

    /* else compute clip */
    /* term1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
    movsd .L_085(%rip), %xmm0   /* 0.85 */
    subsd %xmm8, %xmm0          /* 0.85 - beta */
    movsd .L_010(%rip), %xmm1   /* 0.10 */
    divsd %xmm1, %xmm0          /* (0.85-beta)/0.10 */
    /* clamp to [0,1] */
    movsd .L_zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd .L_one(%rip), %xmm1
    minsd %xmm1, %xmm0          /* term1 in xmm0 */

    /* term2 = max(0, (0.75 - z) / (0.75 - 0.25)) capped at 1 = clamp((0.75-z)/0.5, 0, 1) */
    movsd .L_075(%rip), %xmm1
    subsd %xmm9, %xmm1          /* 0.75 - z */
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

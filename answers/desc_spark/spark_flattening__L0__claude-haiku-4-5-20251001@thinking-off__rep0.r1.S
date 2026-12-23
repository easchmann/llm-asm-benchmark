.globl spark_flattening
.text

/*
 * void spark_flattening(long n, const double *q, double *flat)
 * rdi = n
 * rsi = q
 * rdx = flat
 */

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp           /* Align stack to 16 bytes */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi = n, rsi = q, rdx = flat */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = q */
    mov %rdx, %r14        /* r14 = flat */
    
    xor %r15, %r15        /* r15 = i (loop counter) */
    
.loop_i:
    cmp %r15, %r12
    jle .done
    
    /* m = 1.0 */
    movsd .one(%rip), %xmm0
    
    /* Inner loop: ii from i-1 to i+1 */
    mov %r15, %rbx
    sub $1, %rbx          /* rbx = ii = i - 1 */
    
.loop_ii:
    lea (%r15, 1), %rax
    cmp %rax, %rbx
    jg .inner_done
    
    /* Calculate Q macro: q[7 * ((ii) + 3) + field] */
    /* Base offset for ii: 7 * (ii + 3) * 8 = 56 * (ii + 3) */
    
    mov %rbx, %rax
    add $3, %rax          /* ii + 3 */
    imul $56, %rax        /* 56 * (ii + 3) */
    
    /* dp = Q(ii + 1, PRES) - Q(ii - 1, PRES) */
    mov %rbx, %rcx
    add $4, %rcx          /* ii + 1 + 3 */
    imul $56, %rcx
    add $32, %rcx         /* PRES offset: 4*8 = 32 */
    movsd (%r13, %rcx), %xmm1  /* P(ii+1) */
    
    mov %rbx, %rcx
    add $2, %rcx          /* ii - 1 + 3 */
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm2  /* P(ii-1) */
    
    subsd %xmm2, %xmm1    /* dp = P(ii+1) - P(ii-1) */
    
    /* dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES) */
    mov %rbx, %rcx
    add $5, %rcx          /* ii + 2 + 3 */
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm3  /* P(ii+2) */
    
    mov %rbx, %rcx
    add $1, %rcx          /* ii - 2 + 3 */
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm4  /* P(ii-2) */
    
    subsd %xmm4, %xmm3    /* dp2 = P(ii+2) - P(ii-2) */
    
    /* ad = |dp| */
    movsd %xmm1, %xmm5
    andpd .absmask(%rip), %xmm5
    
    /* ad2 = |dp2| */
    movsd %xmm3, %xmm6
    andpd .absmask(%rip), %xmm6
    
    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    movsd .threshold(%rip), %xmm7
    maxsd %xmm6, %xmm7    /* max(ad2, threshold) */
    movsd %xmm5, %xmm8
    divsd %xmm7, %xmm8    /* beta = ad / max(ad2, threshold) */
    
    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    
    movsd 40(%r13, %rcx), %xmm9   /* Q(ii, GAMC) at offset 40 (5*8) */
    movsd 32(%r13, %rcx), %xmm10  /* Q(ii, PRES) at offset 32 (4*8) */
    
    mulsd %xmm10, %xmm9
    movsd %xmm5, %xmm11
    divsd %xmm9, %xmm11   /* z = ad / (gamma * pressure) */
    
    /* f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.1 */
    movsd .val085(%rip), %xmm4
    subsd %xmm8, %xmm4
    movsd .val01(%rip), %xmm7
    divsd %xmm7, %xmm4    /* f */
    
    /* Clamp f to [0, 1] */
    movsd .one(%rip), %xmm7
    minsd %xmm7, %xmm4
    maxsd .zero(%rip), %xmm4
    
    /* Check if Q(ii + 1, VELX) < Q(ii - 1, VELX) */
    mov %rbx, %rcx
    add $4, %rcx          /* ii + 1 + 3 */
    imul $56, %rcx
    add $8, %rcx          /* VELX at offset 8 (1*8) */
    movsd (%r13, %rcx), %xmm7  /* V(ii+1) */
    
    mov %rbx, %rcx
    add $2, %rcx          /* ii - 1 + 3 */
    imul $56, %rcx
    add $8, %rcx
    movsd (%r13, %rcx), %xmm12 /* V(ii-1) */
    
    ucomisd %xmm12, %xmm7
    jae .velocity_not_less
    
    /* Velocity is less: compute fz */
    movsd .val075(%rip), %xmm7
    subsd %xmm11, %xmm7   /* 0.75 - z */
    movsd .val05(%rip), %xmm9
    divsd %xmm9, %xmm7    /* fz = (0.75 - z) / 0.5 */
    
    /* Clamp fz to [0, 1] */
    movsd .one(%rip), %xmm9
    minsd %xmm9, %xmm7
    maxsd .zero(%rip), %xmm7
    
    /* f = max(f, fz) */
    maxsd %xmm7, %xmm4
    
    jmp .velocity_check_done
    
.velocity_not_less:
    /* f = 1.0 */
    movsd .one(%rip), %xmm4
    
.velocity_check_done:
    
    /* m = min(m, f) */
    minsd %xmm4, %xmm0
    
    add $1, %rbx
    jmp .loop_ii
    
.inner_done:
    
    /* flat[i] = m */
    mov %r15, %rax
    imul $8, %rax
    movsd %xmm0, (%r14, %rax)
    
    add $1, %r15
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $8, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.one:        .double 1.0
.zero:       .double 0.0
.val01:      .double 0.1
.val05:      .double 0.5
.val075:     .double 0.75
.val085:     .double 0.85
.threshold:  .double 1e-99
.absmask:    .quad 0x7fffffffffffffff

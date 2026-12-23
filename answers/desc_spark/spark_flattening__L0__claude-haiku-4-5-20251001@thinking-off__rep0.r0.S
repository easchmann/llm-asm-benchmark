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
    sub $1, %rbx          /* rbx = i - 1 */
    
.loop_ii:
    cmp %r15, %rbx
    jg .inner_done
    
    /* Calculate indices for pressure access */
    /* dp = Q(ii + 1, PRES) - Q(ii - 1, PRES) */
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax          /* (ii + 1 + 3) */
    imul $56, %rax        /* 7 * 8 bytes per cell */
    add $32, %rax         /* PRES is index 4: 4*8 = 32 */
    movsd (%r13, %rax), %xmm1  /* P(ii+1) */
    
    mov %rbx, %rax
    sub $1, %rax
    add $3, %rax          /* (ii - 1 + 3) */
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm2  /* P(ii-1) */
    
    subsd %xmm2, %xmm1    /* dp = P(ii+1) - P(ii-1) */
    
    /* dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES) */
    mov %rbx, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm3  /* P(ii+2) */
    
    mov %rbx, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm4  /* P(ii-2) */
    
    subsd %xmm4, %xmm3    /* dp2 = P(ii+2) - P(ii-2) */
    
    /* ad = |dp| */
    movsd %xmm1, %xmm5
    andpd .absmask(%rip), %xmm5
    
    /* ad2 = |dp2| */
    movsd %xmm3, %xmm6
    andpd .absmask(%rip), %xmm6
    
    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    movsd .threshold(%rip), %xmm7
    comisd %xmm6, %xmm7
    jbe .beta_use_ad2
    movsd .threshold(%rip), %xmm6
.beta_use_ad2:
    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8    /* beta */
    
    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 40(%r13, %rax), %xmm9   /* Q(ii, GAMC) */
    movsd 32(%r13, %rax), %xmm10  /* Q(ii, PRES) */
    
    mulsd %xmm10, %xmm9
    movsd %xmm5, %xmm11
    divsd %xmm9, %xmm11   /* z */
    
    /* f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.1 */
    movsd .val085(%rip), %xmm4
    subsd %xmm8, %xmm4
    movsd .val01(%rip), %xmm7
    divsd %xmm7, %xmm4    /* f */
    
    /* Clamp f to [0, 1] */
    movsd .one(%rip), %xmm7
    comisd %xmm7, %xmm4
    jbe .f_not_greater_1
    movsd .one(%rip), %xmm4
.f_not_greater_1:
    xorpd %xmm7, %xmm7
    comisd %xmm4, %xmm7
    jbe .f_not_less_0
    xorpd %xmm4, %xmm4
.f_not_less_0:
    
    /* Check if Q(ii + 1, VELX) < Q(ii - 1, VELX) */
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add $8, %rax          /* VELX is index 1: 1*8 = 8 */
    movsd (%r13, %rax), %xmm7  /* V(ii+1) */
    
    mov %rbx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add $8, %rax
    movsd (%r13, %rax), %xmm12 /* V(ii-1) */
    
    comisd %xmm12, %xmm7
    jae .velocity_not_less
    
    /* Velocity is less: compute fz */
    movsd .val075(%rip), %xmm7
    subsd %xmm11, %xmm7   /* 0.75 - z */
    movsd .val05(%rip), %xmm9
    divsd %xmm9, %xmm7    /* fz = (0.75 - z) / 0.5 */
    
    /* Clamp fz to [0, 1] */
    movsd .one(%rip), %xmm9
    comisd %xmm9, %xmm7
    jbe .fz_not_greater_1
    movsd .one(%rip), %xmm7
.fz_not_greater_1:
    xorpd %xmm9, %xmm9
    comisd %xmm7, %xmm9
    jbe .fz_not_less_0
    xorpd %xmm7, %xmm7
.fz_not_less_0:
    
    /* f = max(f, fz) */
    comisd %xmm7, %xmm4
    jbe .use_fz
    jmp .keep_f
.use_fz:
    movsd %xmm7, %xmm4
.keep_f:
    jmp .velocity_check_done
    
.velocity_not_less:
    /* f = 1.0 */
    movsd .one(%rip), %xmm4
    
.velocity_check_done:
    
    /* m = min(m, f) */
    comisd %xmm4, %xmm0
    jbe .keep_m
    movsd %xmm4, %xmm0
.keep_m:
    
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
    pop %rbp
    ret

.data
.align 8
.one:        .double 1.0
.val01:      .double 0.1
.val05:      .double 0.5
.val075:     .double 0.75
.val085:     .double 0.85
.threshold:  .double 1e-99
.absmask:    .quad 0x7fffffffffffffff

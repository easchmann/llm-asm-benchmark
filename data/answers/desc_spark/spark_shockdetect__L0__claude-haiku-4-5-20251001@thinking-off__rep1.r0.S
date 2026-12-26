.globl spark_shockdetect
.text

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   rdi = n
   rsi = q
   xmm0 = tiny
   rcx = shock
*/

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = q */
    movsd %xmm0, -8(%rsp)   /* store tiny on stack */
    sub $8, %rsp
    mov %rcx, %rbx          /* rbx = shock */
    
    xor %r8, %r8            /* r8 = i = 0 */
    
    /* Check n >= 1 is satisfied (given by requirements) */
    cmp $0, %r12
    jle .loop_end
    
.loop_i:
    /* Initialize minp and minc to DBL_MAX */
    mov $0x7ff0000000000000, %rax
    movq %rax, %xmm1        /* xmm1 = minp = DBL_MAX */
    movq %rax, %xmm2        /* xmm2 = minc = DBL_MAX */
    
    /* Inner loop: ii = i-1 to i+1 */
    mov %r8, %r9
    dec %r9                 /* ii = i - 1 */
    
.inner_loop:
    cmp %r8, %r9
    jg .inner_end
    
    /* Calculate Q(ii, PRES) - index is 7*(ii+1)+4 */
    mov %r9, %rax
    add $1, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm3  /* xmm3 = pressure */
    
    /* Update minp */
    comisd %xmm3, %xmm1
    jle .skip_minp
    movsd %xmm3, %xmm1
.skip_minp:
    
    /* Calculate sound speed for ii */
    /* sound(q, ii, tiny) */
    mov %r9, %rax
    add $1, %rax
    imul $7, %rax
    
    /* r = Q(ii, DENS) = q[7*(ii+1)+0] */
    movsd (%r13,%rax,8), %xmm4  /* xmm4 = density */
    
    /* gamma = Q(ii, GAMC) = q[7*(ii+1)+5] */
    movsd 40(%r13,%rax,8), %xmm5  /* xmm5 = gamma */
    
    /* pressure already in xmm3 */
    
    /* Load tiny */
    movsd -8(%rsp), %xmm6
    
    /* Check if r > tiny */
    comisd %xmm6, %xmm4
    jle .use_tiny
    movsd %xmm4, %xmm7
    jmp .calc_sound
.use_tiny:
    movsd %xmm6, %xmm7
.calc_sound:
    /* Calculate: sqrt(gamma * pressure / r_effective) */
    mulsd %xmm5, %xmm3      /* xmm3 = gamma * pressure */
    divsd %xmm7, %xmm3      /* xmm3 = gamma * pressure / r */
    sqrtsd %xmm3, %xmm3     /* xmm3 = sqrt(...) = sound speed */
    
    /* Update minc */
    comisd %xmm3, %xmm2
    jle .skip_minc
    movsd %xmm3, %xmm2
.skip_minc:
    
    inc %r9
    jmp .inner_loop
    
.inner_end:
    /* Now calculate divv and gradp for cell i */
    
    /* Q(i+1, VELX) */
    mov %r8, %rax
    add $2, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%r13,%rax,8), %xmm3  /* xmm3 = Q(i+1, VELX) */
    
    /* Q(i-1, VELX) */
    mov %r8, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%r13,%rax,8), %xmm4  /* xmm4 = Q(i-1, VELX) */
    
    /* divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX)) */
    subsd %xmm4, %xmm3
    mulsd .half(%rip), %xmm3   /* xmm3 = divv */
    
    /* Q(i+1, PRES) */
    mov %r8, %rax
    add $2, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm5  /* xmm5 = Q(i+1, PRES) */
    
    /* Q(i-1, PRES) */
    mov %r8, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm6  /* xmm6 = Q(i-1, PRES) */
    
    /* gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES)) */
    subsd %xmm6, %xmm5
    mulsd .half(%rip), %xmm5   /* xmm5 = gradp */
    
    /* gradp = abs(gradp) */
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    andpd %xmm7, %xmm5          /* xmm5 = abs(gradp) */
    
    /* Check: gradp >= 0.5 * minp */
    mulsd .half(%rip), %xmm1   /* xmm1 = 0.5 * minp */
    comisd %xmm5, %xmm1
    jle .not_shock             /* if 0.5*minp > gradp, not a shock */
    
    /* Check: -(0.1 * minc) >= divv, i.e., divv <= -0.1 * minc */
    mulsd .tenth(%rip), %xmm2  /* xmm2 = 0.1 * minc */
    mov $0x8000000000000000, %rax
    movq %rax, %xmm7
    xorpd %xmm7, %xmm2         /* xmm2 = -0.1 * minc */
    
    comisd %xmm3, %xmm2
    jl .not_shock              /* if -0.1*minc < divv, not a shock */
    
    /* It's a shock */
    mov $1, (%rbx,%r8,8)
    jmp .next_i
    
.not_shock:
    mov $0, (%rbx,%r8,8)
    
.next_i:
    inc %r8
    cmp %r12, %r8
    jl .loop_i
    
.loop_end:
    add $8, %rsp
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.half: .double 0.5
.tenth: .double 0.1

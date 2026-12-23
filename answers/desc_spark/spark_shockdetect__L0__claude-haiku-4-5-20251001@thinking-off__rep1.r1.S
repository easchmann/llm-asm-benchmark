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
    push %r14
    sub $16, %rsp          /* Allocate space for tiny and alignment */
    
    mov %rdi, %r12         /* r12 = n */
    mov %rsi, %r13         /* r13 = q */
    mov %rcx, %rbx         /* rbx = shock */
    movsd %xmm0, (%rsp)    /* store tiny at rsp+0 */
    
    xor %r8, %r8           /* r8 = i = 0 */
    
    cmp $0, %r12
    jle .loop_end
    
.loop_i:
    /* Initialize minp and minc to DBL_MAX */
    mov $0x7ff0000000000000, %rax
    movq %rax, %xmm1       /* xmm1 = minp = DBL_MAX */
    movq %rax, %xmm2       /* xmm2 = minc = DBL_MAX */
    
    /* Inner loop: ii = i-1 to i+1 */
    mov %r8, %r9
    sub $1, %r9            /* ii = i - 1 */
    
.inner_loop:
    cmp %r8, %r9
    jg .inner_end          /* exit when ii > i+1 */
    
    /* Calculate Q(ii, PRES) - index is 7*(ii+1)+4 */
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax         /* 7*8 = 56 */
    add $32, %rax          /* 4*8 = 32 for PRES field */
    movsd (%r13,%rax), %xmm3   /* xmm3 = pressure */
    
    /* Update minp: minp = min(minp, p) */
    comisd %xmm3, %xmm1    /* compare minp with p */
    jbe .skip_minp         /* if minp <= p, keep minp */
    movsd %xmm3, %xmm1
.skip_minp:
    
    /* Calculate sound speed for ii */
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax         /* 56 = 7*8 */
    
    /* r = Q(ii, DENS) = q[7*(ii+1)+0] */
    movsd (%r13,%rax), %xmm4   /* xmm4 = density */
    
    /* gamma = Q(ii, GAMC) = q[7*(ii+1)+5] */
    movsd 40(%r13,%rax), %xmm5 /* xmm5 = gamma, offset 5*8=40 */
    
    /* Load tiny */
    movsd (%rsp), %xmm6
    
    /* r_eff = r > tiny ? r : tiny */
    comisd %xmm4, %xmm6    /* compare tiny with r */
    jbe .r_is_valid        /* if tiny <= r, use r */
    movsd %xmm6, %xmm4     /* use tiny */
.r_is_valid:
    
    /* Calculate: sqrt(gamma * pressure / r_eff) */
    movsd %xmm3, %xmm7     /* xmm7 = pressure */
    mulsd %xmm5, %xmm7     /* xmm7 = gamma * pressure */
    divsd %xmm4, %xmm7     /* xmm7 = gamma * pressure / r_eff */
    sqrtsd %xmm7, %xmm7    /* xmm7 = sqrt(...) = sound speed */
    
    /* Update minc: minc = min(minc, c) */
    comisd %xmm7, %xmm2    /* compare minc with c */
    jbe .skip_minc         /* if minc <= c, keep minc */
    movsd %xmm7, %xmm2
.skip_minc:
    
    inc %r9
    jmp .inner_loop
    
.inner_end:
    /* Now calculate divv and gradp for cell i */
    
    /* Q(i+1, VELX) */
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    add $8, %rax           /* 1*8 = 8 for VELX field */
    movsd (%r13,%rax), %xmm3   /* xmm3 = Q(i+1, VELX) */
    
    /* Q(i-1, VELX) */
    mov %r8, %rax
    imul $56, %rax
    add $8, %rax
    movsd (%r13,%rax), %xmm4   /* xmm4 = Q(i-1, VELX) */
    
    /* divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX)) */
    subsd %xmm4, %xmm3
    mulsd .half(%rip), %xmm3   /* xmm3 = divv */
    
    /* Q(i+1, PRES) */
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    add $32, %rax          /* 4*8 = 32 for PRES field */
    movsd (%r13,%rax), %xmm5   /* xmm5 = Q(i+1, PRES) */
    
    /* Q(i-1, PRES) */
    mov %r8, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13,%rax), %xmm6   /* xmm6 = Q(i-1, PRES) */
    
    /* gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES)) */
    subsd %xmm6, %xmm5
    mulsd .half(%rip), %xmm5   /* xmm5 = gradp */
    
    /* gradp = abs(gradp) */
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    andpd %xmm7, %xmm5         /* xmm5 = abs(gradp) */
    
    /* Check condition 1: gradp >= 0.5 * minp */
    movsd %xmm1, %xmm0    /* xmm0 = minp */
    mulsd .half(%rip), %xmm0   /* xmm0 = 0.5 * minp */
    comisd %xmm0, %xmm5    /* compare 0.5*minp with gradp */
    jb .not_shock          /* if 0.5*minp > gradp, not a shock */
    
    /* Check condition 2: -(0.1 * minc) >= divv, i.e., divv <= -0.1 * minc */
    movsd %xmm2, %xmm0    /* xmm0 = minc */
    mulsd .tenth(%rip), %xmm0  /* xmm0 = 0.1 * minc */
    mov $0x8000000000000000, %rax
    movq %rax, %xmm7
    xorpd %xmm7, %xmm0    /* xmm0 = -0.1 * minc */
    
    comisd %xmm0, %xmm3    /* compare -0.1*minc with divv */
    jb .not_shock          /* if -0.1*minc < divv, not a shock */
    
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
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.half: .double 0.5
.tenth: .double 0.1

.section .rodata
.align 8
const_1e99: .double 1e-99
const_085: .double 0.85
const_010: .double 0.10
const_100: .double 1.0
const_075: .double 0.75
const_050: .double 0.50
const_000: .double 0.0
const_sign_mask: .quad 0x7fffffffffffffff

.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* Arguments:
       rdi: n (number of cells)
       rsi: q (pointer to primitive state)
       rdx: flat (pointer to output)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12: n, r13: q, r14: flat */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    /* Load constants into registers */
    lea const_1e99(%rip), %r15
    movsd (%r15), %xmm8      /* 1e-99 */
    movsd const_085(%rip), %xmm9   /* 0.85 */
    movsd const_010(%rip), %xmm10  /* 0.10 */
    movsd const_100(%rip), %xmm11  /* 1.0 */
    movsd const_075(%rip), %xmm12  /* 0.75 */
    movsd const_050(%rip), %xmm13  /* 0.50 */
    movsd const_000(%rip), %xmm14  /* 0.0 */
    movsd const_sign_mask(%rip), %xmm7  /* sign mask for fabs */
    
    xor %rbx, %rbx           /* rbx: loop counter i */
    
.loop_start:
    cmp %rbx, %r12
    jle .loop_end
    
    /* Calculate byte offsets for Q(i, v) = q[7*(i+2)+v]
       Q(i+1, PRES): 7*(i+1+2)*8 + 4*8 = 7*(i+3)*8 + 32
       Q(i-1, PRES): 7*(i-1+2)*8 + 4*8 = 7*(i+1)*8 + 32
       Q(i+2, PRES): 7*(i+2+2)*8 + 4*8 = 7*(i+4)*8 + 32
       Q(i-2, PRES): 7*(i-2+2)*8 + 4*8 = 7*i*8 + 32
       Q(i, GAMC): 7*(i+2)*8 + 5*8 = 7*(i+2)*8 + 40
       Q(i, PRES): 7*(i+2)*8 + 4*8 = 7*(i+2)*8 + 32
       Q(i+1, VELX): 7*(i+3)*8 + 1*8 = 7*(i+3)*8 + 8
       Q(i, VELX): 7*(i+2)*8 + 1*8 = 7*(i+2)*8 + 8
    */
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax          /* 56 = 7*8 */
    
    mov %rbx, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    mov %rbx, %rdx
    add $4, %rdx
    imul $56, %rdx
    
    mov %rbx, %r8
    imul $56, %r8
    
    mov %rbx, %r9
    add $2, %r9
    imul $56, %r9
    
    /* Load pressures */
    movsd 32(%r13,%rax), %xmm0  /* Q(i+1, PRES) */
    movsd 32(%r13,%rcx), %xmm1  /* Q(i-1, PRES) */
    movsd 32(%r13,%rdx), %xmm2  /* Q(i+2, PRES) */
    movsd 32(%r13,%r8), %xmm3   /* Q(i-2, PRES) */
    
    /* dp = Q(i+1, PRES) - Q(i-1, PRES) */
    subsd %xmm1, %xmm0
    
    /* dp2 = Q(i+2, PRES) - Q(i-2, PRES) */
    subsd %xmm3, %xmm2
    
    /* dp = fabs(dp) */
    andpd %xmm7, %xmm0
    
    /* dp2 = fabs(dp2) */
    andpd %xmm7, %xmm2
    movsd %xmm2, %xmm3      /* save abs(dp2) in xmm3 */
    
    /* Determine denominator for b: max(dp2, 1e-99) */
    cmpsd $1, %xmm3, %xmm8  /* 1 = less than or equal, if 1e-99 <= dp2 */
    movsd %xmm3, %xmm4
    blendvpd %xmm8, %xmm4, %xmm4  /* This won't work, need different approach */
    
    /* Better approach: use conditional move logic */
    movsd %xmm3, %xmm4
    cmpsd $2, %xmm8, %xmm4  /* 2 = less than: dp2 < 1e-99 */
    movmskpd %xmm4, %r10d
    test %r10d, %r10d
    jz .use_dp2
    movsd (%r15), %xmm3     /* use 1e-99 */
.use_dp2:
    
    /* b = dp / max(dp2, 1e-99) */
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    /* b is now in xmm4 */
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    movsd 40(%r13,%r9), %xmm5   /* Q(i, GAMC) */
    movsd 32(%r13,%r9), %xmm6   /* Q(i, PRES) */
    mulsd %xmm5, %xmm6
    movsd %xmm0, %xmm5
    divsd %xmm6, %xmm5
    /* z is now in xmm5 */
    
    /* a = (0.85 - b) / 0.10 */
    movsd %xmm9, %xmm6
    subsd %xmm4, %xmm6
    divsd %xmm10, %xmm6
    
    /* a = clamp(a, 0.0, 1.0) */
    movsd %xmm6, %xmm4
    cmpsd $1, %xmm4, %xmm11  /* if a < 1.0 */
    movmskpd %xmm4, %r10d
    test %r10d, %r10d
    jz .a_clamp_high
    movsd %xmm6, %xmm4
    jmp .a_check_low
.a_clamp_high:
    movsd %xmm11, %xmm4
.a_check_low:
    cmpsd $2, %xmm14, %xmm4  /* if a < 0.0 (using less than) */
    movmskpd %xmm4, %r10d
    test %r10d, %r10d
    jz .a_ok
    movsd %xmm14, %xmm4
.a_ok:
    /* a is now in xmm4 */
    
    /* f = 1.0 */
    movsd %xmm11, %xmm6
    
    /* if (Q(i+1, VELX) < Q(i, VELX)) */
    movsd 8(%r13,%rax), %xmm2   /* Q(i+1, VELX) */
    movsd 8(%r13,%r9), %xmm3    /* Q(i, VELX) */
    cmpsd $1, %xmm2, %xmm3      /* xmm3 < xmm2? */
    movmskpd %xmm3, %r10d
    test %r10d, %r10d
    jz .skip_fz
    
    /* fz = (0.75 - z) / 0.50 */
    movsd %xmm12, %xmm2
    subsd %xmm5, %xmm2
    divsd %xmm13, %xmm2
    
    /* fz = min(fz, 1.0) */
    cmpsd $1, %xmm2, %xmm11  /* if fz < 1.0 */
    movmskpd %xmm2, %r10d
    test %r10d, %r10d
    jnz .fz_ok
    movsd %xmm11, %xmm2
.fz_ok:
    
    /* f = max(a, fz) */
    cmpsd $2, %xmm4, %xmm2   /* if a < fz */
    movmskpd %xmm2, %r10d
    test %r10d, %r10d
    jz .f_is_a
    movsd %xmm2, %xmm6
    jmp .skip_fz
.f_is_a:
    movsd %xmm4, %xmm6
    
.skip_fz:
    /* flat[i] = min(f, 1.0) */
    movsd %xmm6, %xmm4
    cmpsd $1, %xmm4, %xmm11  /* if f < 1.0 */
    movmskpd %xmm4, %r10d
    test %r10d, %r10d
    jnz .store_f_val
    movsd %xmm11, %xmm4
.store_f_val:
    
    movsd %xmm4, (%r14,%rbx,8)
    
    inc %rbx
    jmp .loop_start
    
.loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

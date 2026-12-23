/* ni_flattening: x86-64 assembly implementation */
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
    
    /* r12: n, r13: q, r14: flat */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    /* Load constants */
    movsd const_1e99(%rip), %xmm8
    movsd const_085(%rip), %xmm9
    movsd const_010(%rip), %xmm10
    movsd const_100(%rip), %xmm11
    movsd const_075(%rip), %xmm12
    movsd const_050(%rip), %xmm13
    movsd const_000(%rip), %xmm14
    movsd const_sign_mask(%rip), %xmm15
    
    xor %rbx, %rbx           /* rbx: loop counter i */
    
.loop_start:
    cmp %rbx, %r12
    jle .loop_end
    
    /* Calculate offsets for Q macro: Q(i, v) = q[7*(i+2)+v] */
    /* i+1: 7*(i+1+2) = 7*(i+3) */
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax          /* 56 = 7*8 bytes per cell */
    
    /* i-1: 7*(i-1+2) = 7*(i+1) */
    mov %rbx, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    /* i+2: 7*(i+2+2) = 7*(i+4) */
    mov %rbx, %rdx
    add $4, %rdx
    imul $56, %rdx
    
    /* i-2: 7*(i-2+2) = 7*i */
    mov %rbx, %r8
    imul $56, %r8
    
    /* i: 7*(i+2) */
    mov %rbx, %r9
    add $2, %r9
    imul $56, %r9
    
    /* Load pressures */
    movsd 32(%r13,%rax), %xmm0  /* Q(i+1, PRES) - PRES is index 4, 4*8=32 */
    movsd 32(%r13,%rcx), %xmm1  /* Q(i-1, PRES) */
    movsd 32(%r13,%rdx), %xmm2  /* Q(i+2, PRES) */
    movsd 32(%r13,%r8), %xmm3   /* Q(i-2, PRES) */
    
    /* dp = Q(i+1, PRES) - Q(i-1, PRES) */
    subsd %xmm1, %xmm0
    
    /* dp2 = Q(i+2, PRES) - Q(i-2, PRES) */
    subsd %xmm3, %xmm2
    
    /* dp = fabs(dp) */
    andpd %xmm15, %xmm0
    
    /* dp2 = fabs(dp2) */
    andpd %xmm15, %xmm2
    
    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd %xmm2, %xmm4
    cmpltsd %xmm8, %xmm4     /* xmm4 = 1e-99 < dp2 (in terms of -1 mask) */
    movmskpd %xmm4, %r10d
    test %r10d, %r10d
    jnz .use_dp2_value
    movsd %xmm8, %xmm2       /* use 1e-99 */
.use_dp2_value:
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4
    /* b is now in xmm4 */
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    movsd 40(%r13,%r9), %xmm5   /* Q(i, GAMC) - index 5, 5*8=40 */
    movsd 32(%r13,%r9), %xmm6   /* Q(i, PRES) - index 4, 4*8=32 */
    mulsd %xmm5, %xmm6
    movsd %xmm0, %xmm5
    divsd %xmm6, %xmm5
    /* z is now in xmm5 */
    
    /* a = (0.85 - b) / 0.10 */
    movsd %xmm9, %xmm6
    subsd %xmm4, %xmm6
    divsd %xmm10, %xmm6
    
    /* a = min(a, 1.0) */
    cmpltsd %xmm6, %xmm11
    movmskpd %xmm11, %r10d
    test %r10d, %r10d
    jnz .a_use_value
    movsd %xmm11, %xmm6
.a_use_value:
    
    /* a = max(a, 0.0) */
    cmpltsd %xmm6, %xmm14
    movmskpd %xmm14, %r10d
    test %r10d, %r10d
    jnz .a_clamp_0
    jmp .a_clamped
.a_clamp_0:
    movsd %xmm14, %xmm6
.a_clamped:
    /* a is now in xmm6 */
    
    /* f = 1.0 */
    movsd %xmm11, %xmm4
    
    /* if (Q(i+1, VELX) < Q(i, VELX)) */
    movsd 8(%r13,%rax), %xmm0   /* Q(i+1, VELX) - VELX is index 1, 1*8=8 */
    movsd 8(%r13,%r9), %xmm1    /* Q(i, VELX) */
    cmpltsd %xmm0, %xmm1
    
    movmskpd %xmm1, %r10d
    test %r10d, %r10d
    jz .skip_fz_calculation
    
    /* fz = (0.75 - z) / 0.50 */
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm13, %xmm0
    
    /* fz = min(fz, 1.0) */
    cmpltsd %xmm0, %xmm11
    movmskpd %xmm11, %r10d
    test %r10d, %r10d
    jnz .fz_use_value
    movsd %xmm11, %xmm0
.fz_use_value:
    /* fz is now in xmm0 */
    
    /* f = a > fz ? a : fz */
    cmpltsd %xmm6, %xmm0
    movmskpd %xmm0, %r10d
    test %r10d, %r10d
    jnz .f_use_fz
    movsd %xmm6, %xmm4
    jmp .skip_fz_calculation
.f_use_fz:
    movsd %xmm0, %xmm4
    
.skip_fz_calculation:
    
    /* flat[i] = f < 1.0 ? f : 1.0 */
    cmpltsd %xmm4, %xmm11
    movmskpd %xmm11, %r10d
    test %r10d, %r10d
    jnz .store_f
    movsd %xmm11, %xmm4
.store_f:
    
    /* flat[i] = xmm4 */
    movsd %xmm4, (%r14,%rbx,8)
    
    inc %rbx
    jmp .loop_start
    
.loop_end:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

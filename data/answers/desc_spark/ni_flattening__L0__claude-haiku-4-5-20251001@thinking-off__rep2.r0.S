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
    imul $56, %rcx          /* 56 bytes */
    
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
    movsd %xmm0, %xmm4
    xorpd %xmm5, %xmm5
    cmpltsd %xmm4, %xmm5
    andpd %xmm5, %xmm4
    movsd %xmm0, %xmm5
    andnpd %xmm5, %xmm4
    /* Alternative: use bit manipulation for absolute value */
    movsd %xmm0, %xmm4
    mov $0x7fffffffffffffff, %r10
    movq %r10, %xmm5
    andpd %xmm5, %xmm4
    mov %xmm4, %xmm0
    
    /* dp2 = fabs(dp2) */
    movsd %xmm2, %xmm4
    movq %r10, %xmm5
    andpd %xmm5, %xmm4
    mov %xmm4, %xmm2
    
    /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
    movsd %xmm2, %xmm4
    cmpgtsd %xmm8, %xmm4     /* xmm4 = (dp2 > 1e-99) as mask */
    movsd %xmm2, %xmm5
    blendvpd %xmm4, %xmm8, %xmm5  /* select dp2 or 1e-99 */
    
    /* Fallback without blendvpd: */
    movsd %xmm2, %xmm4
    cmpgtsd %xmm8, %xmm4
    movapd %xmm2, %xmm5
    movapd %xmm8, %xmm6
    
    /* Manual blend for SSE2 compatibility */
    movmskpd %xmm4, %eax
    test %eax, %eax
    jnz .use_dp2
    movsd %xmm8, %xmm5
    jmp .after_dp2_select
.use_dp2:
    movsd %xmm2, %xmm5
.after_dp2_select:
    
    /* b = dp / xmm5 */
    movsd %xmm0, %xmm4
    divsd %xmm5, %xmm4
    
    /* z = dp / (Q(i, GAMC) * Q(i, PRES)) */
    movsd 40(%r13,%r9), %xmm6   /* Q(i, GAMC) - index 5, 5*8=40 */
    movsd 32(%r13,%r9), %xmm7   /* Q(i, PRES) - index 4, 4*8=32 */
    mulsd %xmm6, %xmm7
    movsd %xmm0, %xmm5
    divsd %xmm7, %xmm5
    
    /* a = (0.85 - b) / 0.10 */
    movsd %xmm4, %xmm6
    movsd %xmm9, %xmm7
    subsd %xmm6, %xmm7
    divsd %xmm10, %xmm7
    
    /* a = min(a, 1.0) */
    movsd %xmm7, %xmm6
    cmpgtsd %xmm11, %xmm6
    movmskpd %xmm6, %eax
    test %eax, %eax
    jnz .a_clamp_1
    movsd %xmm7, %xmm6
    jmp .a_clamp_check_0
.a_clamp_1:
    movsd %xmm11, %xmm6
.a_clamp_check_0:
    
    /* a = max(a, 0.0) */
    movsd %xmm6, %xmm7
    cmpltsd %xmm14, %xmm7
    movmskpd %xmm7, %eax
    test %eax, %eax
    jnz .a_clamp_0
    movsd %xmm6, %xmm7
    jmp .a_clamped
.a_clamp_0:
    movsd %xmm14, %xmm7
.a_clamped:
    
    /* f = 1.0 */
    movsd %xmm11, %xmm4
    
    /* if (Q(i+1, VELX) < Q(i, VELX)) */
    movsd 8(%r13,%rax), %xmm6   /* Q(i+1, VELX) - VELX is index 1, 1*8=8 */
    movsd 8(%r13,%r9), %xmm3    /* Q(i, VELX) */
    cmpltsd %xmm3, %xmm6
    
    movmskpd %xmm6, %eax
    test %eax, %eax
    jz .skip_fz_calculation
    
    /* fz = (0.75 - z) / 0.50 */
    movsd %xmm5, %xmm6
    movsd %xmm12, %xmm3
    subsd %xmm6, %xmm3
    divsd %xmm13, %xmm3
    
    /* fz = min(fz, 1.0) */
    movsd %xmm3, %xmm6
    cmpgtsd %xmm11, %xmm6
    movmskpd %xmm6, %eax
    test %eax, %eax
    jnz .fz_clamp_1
    movsd %xmm3, %xmm6
    jmp .fz_clamped
.fz_clamp_1:
    movsd %xmm11, %xmm6
.fz_clamped:
    
    /* f = a > fz ? a : fz */
    movsd %xmm7, %xmm3
    cmpgtsd %xmm6, %xmm3
    movmskpd %xmm3, %eax
    test %eax, %eax
    jnz .f_use_a
    movsd %xmm6, %xmm4
    jmp .skip_fz_calculation
.f_use_a:
    movsd %xmm7, %xmm4
    
.skip_fz_calculation:
    
    /* flat[i] = f < 1.0 ? f : 1.0 */
    movsd %xmm4, %xmm6
    cmpltsd %xmm11, %xmm6
    movmskpd %xmm6, %eax
    test %eax, %eax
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

.globl ni_flattening

.section .data
.align 8
const_1e_minus_99: .double 1e-99
const_0p85: .double 0.85
const_0p10: .double 0.10
const_0p75: .double 0.75
const_0p50: .double 0.50
const_1p0: .double 1.0
const_0p0: .double 0.0

.section .text
.align 16
ni_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n
    # rsi = q
    # rdx = flat
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = q
    mov %rdx, %r14        # r14 = flat
    
    xor %r15, %r15        # r15 = i (loop counter)
    
.Lloop_i:
    cmp %r15, %r12
    jle .Lloop_end
    
    # Compute indices for Q macro: Q(i,v) = q[7*(i+2)+v]
    mov %r15, %rax
    add $2, %rax           # rax = i+2
    imul $56, %rax         # rax = (i+2)*7*8 = offset for cell i in bytes
    
    mov %r15, %rbx
    add $3, %rbx           # rbx = i+3 for Q(i+1,*)
    imul $56, %rbx
    
    mov %r15, %rcx
    add $1, %rcx           # rcx = i+1 for Q(i-1,*)
    imul $56, %rcx
    
    mov %r15, %r8
    add $4, %r8            # r8 = i+4 for Q(i+2,*)
    imul $56, %r8
    
    mov %r15, %r9
    imul $56, %r9          # r9 = i for Q(i-2,*)
    
    # Load pressures for dp calculation
    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    # PRES is index 4
    movsd 32(%r13,%rbx), %xmm0   # xmm0 = Q(i+1, PRES)
    movsd 32(%r13,%rcx), %xmm1   # xmm1 = Q(i-1, PRES)
    subsd %xmm1, %xmm0            # xmm0 = dp
    
    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd 32(%r13,%r8), %xmm2    # xmm2 = Q(i+2, PRES)
    movsd 32(%r13,%r9), %xmm3    # xmm3 = Q(i-2, PRES)
    subsd %xmm3, %xmm2            # xmm2 = dp2
    
    # Take absolute values
    # dp = dp < 0 ? -dp : dp
    movsd %xmm0, %xmm4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    jge .Ldp_positive
    negsd %xmm0
.Ldp_positive:
    
    # dp2 = dp2 < 0 ? -dp2 : dp2
    movsd %xmm2, %xmm4
    comisd %xmm5, %xmm4
    jge .Ldp2_positive
    negsd %xmm2
.Ldp2_positive:
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd const_1e_minus_99(%rip), %xmm6
    movsd %xmm2, %xmm7
    comisd %xmm6, %xmm7
    jg .Ldp2_large
    movsd %xmm6, %xmm2
.Ldp2_large:
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3            # xmm3 = b
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    # GAMC is index 5, PRES is index 4
    movsd 40(%r13,%rax), %xmm7   # xmm7 = Q(i, GAMC)
    movsd 32(%r13,%rax), %xmm6   # xmm6 = Q(i, PRES)
    mulsd %xmm7, %xmm6            # xmm6 = Q(i, GAMC) * Q(i, PRES)
    movsd %xmm0, %xmm8
    divsd %xmm6, %xmm8            # xmm8 = z
    
    # a = (0.85 - b) / 0.10
    movsd const_0p85(%rip), %xmm4
    subsd %xmm3, %xmm4            # xmm4 = 0.85 - b
    movsd const_0p10(%rip), %xmm5
    divsd %xmm5, %xmm4            # xmm4 = a
    
    # a = a < 1.0 ? a : 1.0
    movsd const_1p0(%rip), %xmm5
    movsd %xmm4, %xmm6
    comisd %xmm5, %xmm6
    jle .La_not_gt_1
    movsd %xmm5, %xmm4
.La_not_gt_1:
    
    # a = a > 0.0 ? a : 0.0
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm4
    jg .La_not_lt_0
    xorpd %xmm4, %xmm4
.La_not_lt_0:
    
    # f = 1.0
    movsd const_1p0(%rip), %xmm9
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    # VELX is index 1
    movsd 8(%r13,%rbx), %xmm10   # xmm10 = Q(i+1, VELX)
    movsd 8(%r13,%rax), %xmm11   # xmm11 = Q(i, VELX)
    comisd %xmm11, %xmm10
    jge .Lskip_fz_calc
    
    # fz = (0.75 - z) / 0.50
    movsd const_0p75(%rip), %xmm6
    subsd %xmm8, %xmm6            # xmm6 = 0.75 - z
    movsd const_0p50(%rip), %xmm7
    divsd %xmm7, %xmm6            # xmm6 = fz
    
    # fz = fz < 1.0 ? fz : 1.0
    movsd const_1p0(%rip), %xmm7
    movsd %xmm6, %xmm5
    comisd %xmm7, %xmm5
    jle .Lfz_not_gt_1
    movsd %xmm7, %xmm6
.Lfz_not_gt_1:
    
    # f = a > fz ? a : fz
    movsd %xmm4, %xmm5
    comisd %xmm6, %xmm5
    jle .Lf_is_fz
    movsd %xmm4, %xmm9
    jmp .Lskip_fz_calc
.Lf_is_fz:
    movsd %xmm6, %xmm9
    
.Lskip_fz_calc:
    # flat[i] = f < 1.0 ? f : 1.0
    movsd const_1p0(%rip), %xmm5
    movsd %xmm9, %xmm6
    comisd %xmm5, %xmm6
    jl .Lf_is_less_than_1
    movsd %xmm5, %xmm9
.Lf_is_less_than_1:
    
    movsd %xmm9, (%r14,%r15,8)
    
    inc %r15
    jmp .Lloop_i
    
.Lloop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

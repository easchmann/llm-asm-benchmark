.section .rodata
const_0:    .double 0.0
const_1:    .double 1.0
const_010:  .double 0.10
const_050:  .double 0.50
const_075:  .double 0.75
const_085:  .double 0.85
const_1e99: .double 1e-99

.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q pointer
    movq %rdx, %r14        # r14 = flat pointer
    
    xorq %r8, %r8          # r8 = i (loop counter)

.L_loop:
    cmpq %r12, %r8
    jge .L_loop_end
    
    movq %r8, %rax         # rax = i
    
    # Load p[i-2]: offset = 56*i + 32
    movq %rax, %r9
    imulq $56, %r9
    movsd 32(%r13, %r9), %xmm0
    
    # Load p[i-1]: offset = 56*(i+1) + 32
    movq %rax, %r9
    addq $1, %r9
    imulq $56, %r9
    movsd 32(%r13, %r9), %xmm1
    
    # Load p[i], u[i], gamma[i]: offset base = 56*(i+2)
    movq %rax, %r9
    addq $2, %r9
    imulq $56, %r9
    movsd 32(%r13, %r9), %xmm2
    movsd 8(%r13, %r9), %xmm3
    movsd 40(%r13, %r9), %xmm4
    
    # Load p[i+1], u[i+1]: offset base = 56*(i+3)
    movq %rax, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13, %r9), %xmm5
    movsd 8(%r13, %r9), %xmm6
    
    # Load p[i+2]: offset = 56*(i+4) + 32
    movq %rax, %r9
    addq $4, %r9
    imulq $56, %r9
    movsd 32(%r13, %r9), %xmm7
    
    # Compute d1 = |p[i+1] - p[i-1]|
    movsd %xmm5, %xmm8
    subsd %xmm1, %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm8, %xmm9
    jbe .L_d1_pos
    # d1 is negative, negate it
    subsd %xmm8, %xmm9    # xmm9 = 0 - xmm8 = -d1
    movsd %xmm9, %xmm8    # xmm8 = -d1
.L_d1_pos:
    
    # Compute d2 = |p[i+2] - p[i-2]|
    movsd %xmm7, %xmm9
    subsd %xmm0, %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm9, %xmm10
    jbe .L_d2_pos
    # d2 is negative, negate it
    subsd %xmm9, %xmm10   # xmm10 = 0 - xmm9 = -d2
    movsd %xmm10, %xmm9   # xmm9 = -d2
.L_d2_pos:
    
    # Compute b = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm10
    comisd %xmm9, %xmm10
    jle .L_b_use_d2
    movsd %xmm10, %xmm9
.L_b_use_d2:
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    
    # Compute z = d1 / (gamma[i] * p[i])
    movsd %xmm4, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    
    # Compute a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm13
    subsd %xmm10, %xmm13
    movsd const_010(%rip), %xmm11
    divsd %xmm11, %xmm13
    
    movsd const_1(%rip), %xmm11
    comisd %xmm11, %xmm13
    jle .L_a_clamp_min
    movsd %xmm11, %xmm13
.L_a_clamp_min:
    
    movsd const_0(%rip), %xmm11
    comisd %xmm11, %xmm13
    jge .L_a_done
    movsd %xmm11, %xmm13
.L_a_done:
    
    # Initialize f = 1
    movsd const_1(%rip), %xmm14
    
    # Check if u[i+1] < u[i]
    comisd %xmm3, %xmm6
    jae .L_f_done
    
    # Compute f = max(a, min(1, (0.75 - z) / 0.50))
    movsd const_075(%rip), %xmm11
    subsd %xmm12, %xmm11
    movsd const_050(%rip), %xmm15
    divsd %xmm15, %xmm11
    
    movsd const_1(%rip), %xmm15
    comisd %xmm15, %xmm11
    jle .L_temp_clamp_min
    movsd %xmm15, %xmm11
.L_temp_clamp_min:
    
    # f = max(a, temp)
    comisd %xmm13, %xmm11
    jle .L_f_use_a
    movsd %xmm11, %xmm14
    jmp .L_f_done
.L_f_use_a:
    movsd %xmm13, %xmm14

.L_f_done:
    # Compute flat[i] = min(1, f)
    movsd const_1(%rip), %xmm11
    comisd %xmm11, %xmm14
    jle .L_store
    movsd %xmm11, %xmm14
    
.L_store:
    # Store flat[i]
    movq %r8, %rax
    shlq $3, %rax
    movsd %xmm14, (%r14, %rax)
    
    incq %r8
    jmp .L_loop

.L_loop_end:
    popq %r14
    popq %r13
    popq %r12
    ret

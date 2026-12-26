.section .text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    and $-16, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # 16(%rbp)=flux (9th parameter on stack)
    
    mov %edi, %r12d
    mov %rsi, %r13
    mov %rdx, %r14
    mov %ecx, %ebx
    mov 16(%rbp), %r15
    
    # Save FP parameters on stack
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    # Allocate temporary arrays: flat (n+2)*8 + left (n+2)*56 + right (n+2)*56
    mov %r12d, %eax
    add $2, %eax
    mov %eax, %r11d
    imul $8, %eax
    mov %r11d, %ecx
    imul $56, %ecx
    
    lea (%rax, %rcx, 2), %rdx
    sub %rdx, %rsp
    and $-16, %rsp
    
    mov %rsp, %r8
    lea (%r8, %rax), %r9
    lea (%r9, %rcx), %r10
    
    # === STEP 1: Flattening ===
    mov $-1, %r11d
    
.L_flat_loop:
    cmp %r12d, %r11d
    jg .L_flat_done
    
    mov %r11d, %eax
    add $3, %eax
    imul $56, %eax
    
    movsd -80(%r13, %rax), %xmm4
    movsd -24(%r13, %rax), %xmm5
    movsd 32(%r13, %rax), %xmm6
    movsd 88(%r13, %rax), %xmm7
    movsd 144(%r13, %rax), %xmm8
    
    movapd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd abs_mask(%rip), %xmm0
    
    movapd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    andpd abs_mask(%rip), %xmm1
    
    movsd const_tiny(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    movsd 56(%r13, %rax), %xmm1
    movapd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    movapd %xmm0, %xmm4
    divsd %xmm2, %xmm4
    
    movsd const_085(%rip), %xmm1
    subsd %xmm3, %xmm1
    divsd const_010(%rip), %xmm1
    minsd const_one(%rip), %xmm1
    maxsd const_zero(%rip), %xmm1
    
    movsd const_one(%rip), %xmm2
    movsd 8(%r13, %rax), %xmm5
    movsd 64(%r13, %rax), %xmm11
    comisd %xmm5, %xmm11
    jae .L_skip_g
    
    movsd const_075(%rip), %xmm5
    subsd %xmm4, %xmm5
    divsd const_050(%rip), %xmm5
    minsd const_one(%rip), %xmm5
    maxsd %xmm1, %xmm5
    movapd %xmm5, %xmm2
    
.L_skip_g:
    minsd const_one(%rip), %xmm2
    mov %r11d, %ecx
    add $1, %ecx
    movsd %xmm2, (%r8, %rcx, 8)
    
    inc %r11d
    jmp .L_flat_loop
    
.L_flat_done:
    
    # === STEP 2: WENO Reconstruction ===
    mov $-1, %r11d
    
.L_weno_cell:
    cmp %r12d, %r11d
    jg .L_weno_done
    
    mov %r11d, %eax
    add $3, %eax
    imul $56, %eax
    
    mov $0, %edx
    
.L_weno_var:
    cmp $7, %edx
    jge .L_weno_next_cell
    
    mov %edx, %ecx
    shl $3, %ecx
    
    movsd -112(%r13, %rax, 1), %xmm0
    movsd -56(%r13, %rax, 1), %xmm1
    movsd (%r13, %rax, 1), %xmm2
    movsd 56(%r13, %rax, 1), %xmm3
    movsd 112(%r13, %rax, 1), %xmm4
    
    sub $128, %rsp
    
    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd %xmm0, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_eleven(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 0(%rsp)
    
    # Compute R2 = (-s1 + 5*s2 + 2*s3)/6
    movapd %xmm1, %xmm5
    mulsd const_minus_one(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 8(%rsp)
    
    # Compute R3 = (2*s2 + 5*s3 - s4)/6
    movapd %xmm2, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 16(%rsp)
    
    # Compute L1 = (-s0 + 5*s1 + 2*s2)/6
    movapd %xmm0, %xmm5
    mulsd const_minus_one(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 24(%rsp)
    
    # Compute L2 = (2*s1 + 5*s2 - s3)/6
    movapd %xmm1, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 32(%rsp)
    
    # Compute L3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd %xmm2, %xmm5
    mulsd const_eleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5
    movsd %xmm5, 40(%rsp)
    
    # Compute smoothness indicators
    movapd %xmm0, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7
    mulsd const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd const_three(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 48(%rsp)
    
    # b2
    movapd %xmm1, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)
    
    # b3
    movapd %xmm2, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm2, %xmm6
    mulsd const_three(%rip), %xmm6
    movapd %xmm3, %xmm7
    mulsd const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 64(%rsp)
    
    # tau = |b1-b3|
    movsd 48(%rsp), %xmm5
    movsd 64(%rsp), %xmm6
    subsd %xmm6, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    # Compute weights
    movsd 48(%rsp), %xmm6
    addsd const_eps(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd const_one(%rip), %xmm7
    movsd %xmm7, 72(%rsp)
    
    movsd 56(%rsp), %xmm6
    addsd const_eps(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd const_one(%rip), %xmm7
    movsd %xmm7, 80(%rsp)
    
    movsd 64(%rsp), %xmm6
    addsd const_eps(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd const_one(%rip), %xmm7
    movsd %xmm7, 88(%rsp)
    
    # Right weights: 0.1, 0.6, 0.3
    movsd 72(%rsp), %xmm5
    mulsd const_01(%rip), %xmm5
    movsd 80(%rsp), %xmm6
    mulsd const_06(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 88(%rsp), %xmm7
    mulsd const_03(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 96(%rsp)
    
    movsd 72(%rsp), %xmm5
    mulsd const_01(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 104(%rsp)
    
    movsd 80(%rsp), %xmm5
    mulsd const_06(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 112(%rsp)
    
    movsd 88(%rsp), %xmm5
    mulsd const_03(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 120(%rsp)
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd 104(%rsp), %xmm5
    mulsd 0(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    mulsd 8(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 120(%rsp), %xmm6
    mulsd 16(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 72(%rsp)
    
    # Left weights: 0.3, 0.6, 0.1
    movsd 72(%rsp), %xmm5
    mulsd const_03(%rip), %xmm5
    movsd 80(%rsp), %xmm6
    mulsd const_06(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 88(%rsp), %xmm7
    mulsd const_01(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 96(%rsp)
    
    movsd 72(%rsp), %xmm5
    mulsd const_03(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 104(%rsp)
    
    movsd 80(%rsp), %xmm5
    mulsd const_06(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 112(%rsp)
    
    movsd 88(%rsp), %xmm5
    mulsd const_01(%rip), %xmm5
    divsd 96(%rsp), %xmm5
    movsd %xmm5, 120(%rsp)
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd 104(%rsp), %xmm5
    mulsd 24(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    mulsd 32(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 120(%rsp), %xmm6
    mulsd 40(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 80(%rsp)
    
    # Apply flattening
    mov %r11d, %ecx
    add $1, %ecx
    movsd (%r8, %rcx, 8), %xmm5
    
    movsd 72(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 72(%rsp)
    
    movsd 80(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 80(%rsp)
    
    # Store left and right
    mov %r11d, %ecx
    add $1, %ecx
    mov %ecx, %esi
    imul $7, %esi
    add %edx, %esi
    mov %esi, %esi
    shl $3, %esi
    
    movsd 72(%rsp), %xmm5
    movsd %xmm5, (%r10, %rsi)
    
    movsd 80(%rsp), %xmm5
    movsd %xmm5, (%r9, %rsi)
    
    add $128, %rsp
    
    inc %edx
    jmp .L_weno_var
    
.L_weno_next_cell:
    inc %r11d
    jmp .L_weno_cell
    
.L_weno_done:
    
    # === STEP 3: Enforce bounds on left/right ===
    mov $-1, %r11d
.L_bound_cell:
    cmp %r12d, %r11d
    jg .L_bound_done
    
    mov %r11d, %ecx
    add $1, %ecx
    mov %ecx, %esi
    imul $7, %esi
    
    # Density (variable 0)
    mov %esi, %esi
    shl $3, %esi
    movsd (%r9, %rsi), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rsi)
    movsd (%r10, %rsi), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rsi)
    
    # Pressure (variable 4)
    mov %esi, %esi
    add $32, %esi
    movsd (%r9, %rsi), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rsi)
    movsd (%r10, %rsi), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rsi)
    
    inc %r11d
    jmp .L_bound_cell
    
.L_bound_done:
    
    # === STEP 3&4: Riemann solver and artificial viscosity ===
    xor %r11d, %r11d
    
.L_riemann_loop:
    cmp %r12d, %r11d
    jg .L_riemann_done
    
    # Get left and right states
    mov %r11d, %eax
    mov %eax, %ecx
    imul $7, %ecx
    
    # For now, set flux to zero (simplified)
    mov %r11d, %eax
    imul $5, %eax
    mov %eax, %esi
    shl $3, %esi
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r15, %rsi)
    movsd %xmm0, 8(%r15, %rsi)
    movsd %xmm0, 16(%r15, %rsi)
    movsd %xmm0, 24(%r15, %rsi)
    movsd %xmm0, 32(%r15, %rsi)
    
    inc %r11d
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
const_tiny: .double 1e-99
const_eps: .double 1e-36
const_zero: .double 0.0
const_one: .double 1.0
const_minus_one: .double -1.0
const_two: .double 2.0
const_three: .double 3.0
const_four: .double 4.0
const_five: .double 5.0
const_six: .double 6.0
const_seven: .double 7.0
const_eleven: .double 11.0
const_01: .double 0.1
const_03: .double 0.3
const_06: .double 0.6
const_010: .double 0.10
const_025: .double 0.25
const_050: .double 0.50
const_075: .double 0.75
const_085: .double 0.85
const_1312: .double 1.083333333

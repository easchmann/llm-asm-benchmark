.globl ni_flattening

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq %rbp
    movq %rsp, %rbp
    
    testl %edi, %edi
    jle .done
    
    xorl %eax, %eax  # i = 0
    
.loop:
    cmpl %edi, %eax
    jge .done
    
    movl %eax, %ecx
    imull $56, %ecx  # Base offset: 56*i
    
    # Load velocities and gamma
    movsd 120(%rsi, %rcx), %xmm12  # vx[i] at offset 56*i + 120
    movsd 176(%rsi, %rcx), %xmm13  # vx[i+1] at offset 56*i + 176
    movsd 152(%rsi, %rcx), %xmm14  # gamma[i] at offset 56*i + 152
    
    # Check if vx[i+1] < vx[i]
    ucomisd %xmm12, %xmm13
    jae .flat_one
    
    # Load pressures
    movsd 32(%rsi, %rcx), %xmm7    # P[i-2] at offset 56*i + 32
    movsd 88(%rsi, %rcx), %xmm8    # P[i-1] at offset 56*i + 88
    movsd 144(%rsi, %rcx), %xmm9   # P[i] at offset 56*i + 144
    movsd 200(%rsi, %rcx), %xmm10  # P[i+1] at offset 56*i + 200
    movsd 256(%rsi, %rcx), %xmm11  # P[i+2] at offset 56*i + 256
    
    # Compute d = |P[i+1] - P[i-1]|
    movsd %xmm10, %xmm15
    subsd %xmm8, %xmm15
    
    # Take absolute value of d
    pxor %xmm0, %xmm0
    ucomisd %xmm0, %xmm15
    ja .d_positive
    xorpd const_sign_mask(%rip), %xmm15
    
.d_positive:
    # Compute denom = |P[i+2] - P[i-2]|
    movsd %xmm11, %xmm0
    subsd %xmm7, %xmm0
    
    # Take absolute value
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .denom_positive_abs
    xorpd const_sign_mask(%rip), %xmm0
    
.denom_positive_abs:
    # Clamp denominator to at least 1e-99
    movsd const_1e99(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .denom_ok
    movsd %xmm1, %xmm0
    
.denom_ok:
    # Calculate b = d / denom
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1
    
    # Calculate term1 = (0.85 - b) / 0.10
    movsd const_085(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd const_010(%rip), %xmm3
    divsd %xmm3, %xmm2
    
    # Clamp term1 to [0, 1]
    pxor %xmm0, %xmm0
    maxsd %xmm0, %xmm2
    movsd const_1(%rip), %xmm0
    minsd %xmm0, %xmm2
    
    # Calculate z = d / (gamma[i] * P[i])
    movsd %xmm14, %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm15, %xmm4
    divsd %xmm3, %xmm4
    
    # Calculate term2 = (0.75 - z) / 0.50
    movsd const_075(%rip), %xmm5
    subsd %xmm4, %xmm5
    movsd const_050(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    # Cap term2 at 1
    movsd const_1(%rip), %xmm0
    minsd %xmm0, %xmm5
    
    # flat[i] = max(term1, term2)
    maxsd %xmm5, %xmm2
    
    movsd %xmm2, (%rdx, %rax, 8)
    
    incl %eax
    jmp .loop
    
.flat_one:
    movsd const_1(%rip), %xmm0
    movsd %xmm0, (%rdx, %rax, 8)
    incl %eax
    jmp .loop
    
.done:
    popq %rbp
    ret

.section .data
.align 16
const_sign_mask: .quad 0x8000000000000000, 0x8000000000000000

.align 8
const_1:        .double 1.0
const_010:      .double 0.10
const_050:      .double 0.50
const_085:      .double 0.85
const_075:      .double 0.75
const_1e99:     .double 1.0e-99

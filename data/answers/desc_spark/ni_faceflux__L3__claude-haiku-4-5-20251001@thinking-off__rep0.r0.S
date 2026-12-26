.globl ni_faceflux
.text

# Arguments (System V calling convention):
# rdi: long n
# rsi: const double *q
# rdx: const long *shock
# rcx: long hybrid
# xmm0: double tiny
# xmm1: double smalldens
# xmm2: double smallpres
# xmm3: double cvisc
# r8: double *flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $496, %rsp  # 62*8 bytes for local variables
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in local storage
    mov %rdi, -8(%rbp)    # n
    mov %rsi, -16(%rbp)   # q
    mov %rdx, -24(%rbp)   # shock
    mov %rcx, -32(%rbp)   # hybrid
    movsd %xmm0, -40(%rbp) # tiny
    movsd %xmm1, -48(%rbp) # smalldens
    movsd %xmm2, -56(%rbp) # smallpres
    movsd %xmm3, -64(%rbp) # cvisc
    mov %r8, -72(%rbp)    # flux
    
    # State arrays for face reconstruction (left and right states at each face)
    # Layout: -200(%rbp) through -72(%rbp)-1 reserved for data
    # Local arrays start at -400(%rbp)
    
    mov $0, %r12          # face counter
    mov -8(%rbp), %r13    # n
    
    # Step 1: Compute flattening coefficients
    mov $-1, %r14         # cell counter c from -1 to n
    
flattening_loop:
    cmp %r13, %r14
    jg flattening_done
    
    # Access q for cells c-1, c, c+1
    mov -16(%rbp), %rsi   # q pointer
    
    # Get indices in q array
    # cell i is at q[7*(i+3)+v]
    mov %r14, %rax
    add $3, %rax
    imul $7, %rax
    mov %rax, %r15        # offset for cell c in units of doubles
    
    # Get pressure of c-1, c, c+1
    mov %r14, %rax
    add $2, %rax
    imul $56, %rax        # 7*8 bytes
    add %rsi, %rax
    movsd 32(%rax), %xmm4  # pressure c-1
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm5  # pressure c
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm6  # pressure c+1
    
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm7  # pressure c-2
    
    mov %r14, %rax
    add $5, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm8  # pressure c+2
    
    # Compute flattening coefficient
    # d = |p(c+1) - p(c-1)|
    movsd %xmm6, %xmm9
    subsd %xmm4, %xmm9
    andpd cvmask(%rip), %xmm9  # absolute value
    
    # denom = |p(c+2) - p(c-2)|, at least 1e-99
    movsd %xmm8, %xmm10
    subsd %xmm7, %xmm10
    andpd cvmask(%rip), %xmm10
    movsd tiny_const(%rip), %xmm11  # 1e-99
    maxsd %xmm11, %xmm10
    
    # b = d / denom
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11
    
    # z = d / (gamma * p(c))
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 40(%rax), %xmm12  # gamma
    movsd 32(%rax), %xmm13  # pressure c
    mulsd %xmm12, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14
    
    # Check if u(c+1) < u(c)
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm15  # u(c)
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm12  # u(c+1)
    
    ucomisd %xmm12, %xmm15
    jbe flat_coeff_1
    
    # u(c+1) < u(c): compute max((0.85-b)/0.10, (0.75-z)/0.50) clamped to [0,1]
    movsd const_085(%rip), %xmm4
    subsd %xmm11, %xmm4
    divsd const_010(%rip), %xmm4
    movsd const_zero(%rip), %xmm5
    movsd const_one(%rip), %xmm6
    maxsd %xmm5, %xmm4
    minsd %xmm6, %xmm4
    
    movsd const_075(%rip), %xmm7
    subsd %xmm14, %xmm7
    divsd const_050(%rip), %xmm7
    minsd %xmm6, %xmm7
    
    maxsd %xmm4, %xmm7
    minsd %xmm6, %xmm7
    jmp flat_coeff_store
    
flat_coeff_1:
    movsd const_one(%rip), %xmm7
    
flat_coeff_store:
    # Store flattening coefficient
    # flat[c] at -112(%rbp) + (c+1)*8
    mov %r14, %rax
    add $1, %rax
    mov %rax, %rbx
    imul $8, %rbx
    movsd %xmm7, -112(%rbp, %rbx)
    
    inc %r14
    jmp flattening_loop
    
flattening_done:
    
    # Step 2: Reconstruction
    mov $-1, %r14
    
reconstruction_loop:
    cmp %r13, %r14
    jg reconstruction_done
    
    mov -16(%rbp), %rsi
    
    # For each of 7 variables
    mov $0, %r15
    
recon_var_loop:
    cmp $7, %r15
    jge recon_var_done
    
    # Get 5 stencil values s0..s4 from cells c-2..c+2
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    add %rsi, %rax
    mov %r15, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm0   # s0
    
    mov %r14, %rax
    add $2, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd (%rax, %rbx), %xmm1   # s1
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd (%rax, %rbx), %xmm2   # s2
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd (%rax, %rbx), %xmm3   # s3
    
    mov %r14, %rax
    add $5, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd (%rax, %rbx), %xmm4   # s4
    
    # Compute b1, b2, b3 and tau
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    movsd const_four(%rip), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd const_three(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    # b1 in xmm5
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    movsd const_two(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_025(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    # b2 in xmm6
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    movsd const_two(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd const_three(%rip), %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    movsd const_four(%rip), %xmm8
    movsd %xmm3, %xmm10
    mulsd %xmm8, %xmm10
    subsd %xmm10, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9
    movsd const_025(%rip), %xmm8
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    # b3 in xmm7
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd cvmask(%rip), %xmm8
    
    # c_k = 1 + tau / (b_k + 1e-36)
    movsd tiny_const2(%rip), %xmm9
    
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_one(%rip), %xmm10
    addsd %xmm10, %xmm11
    # c1 in xmm11
    
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    movsd const_one(%rip), %xmm10
    addsd %xmm10, %xmm12
    # c2 in xmm12
    
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm13
    divsd %xmm10, %xmm13
    movsd const_one(%rip), %xmm10
    addsd %xmm10, %xmm13
    # c3 in xmm13
    
    # Compute right-face value
    # r0 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd const_two(%rip), %xmm10
    mulsd %xmm0, %xmm10
    movsd const_seven(%rip), %xmm14
    movsd %xmm1, %xmm9
    mulsd %xmm14, %xmm9
    subsd %xmm9, %xmm10
    movsd const_11(%rip), %xmm9
    movsd %xmm2, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm10
    movsd const_six(%rip), %xmm9
    divsd %xmm9, %xmm10
    
    # r1 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm1, %xmm9
    negsd %xmm9
    movsd const_five(%rip), %xmm14
    movsd %xmm2, %xmm19
    mulsd %xmm14, %xmm19
    addsd %xmm19, %xmm9
    movsd const_two(%rip), %xmm14
    movsd %xmm3, %xmm19
    mulsd %xmm14, %xmm19
    addsd %xmm19, %xmm9
    movsd const_six(%rip), %xmm14
    divsd %xmm14, %xmm9
    
    # r2 = (2*s2 + 5*s3 - s4) / 6
    movsd const_two(%rip), %xmm14
    movsd %xmm2, %xmm19
    mulsd %xmm14, %xmm19
    movsd const_five(%rip), %xmm14
    movsd %xmm3, %xmm20
    mulsd %xmm14, %xmm20
    addsd %xmm20, %xmm19
    subsd %xmm4, %xmm19
    movsd const_six(%rip), %xmm14
    divsd %xmm14, %xmm19
    
    # Weights: 0.1 c1, 0.6 c2, 0.3 c3 normalized
    movsd const_01(%rip), %xmm14
    mulsd %xmm11, %xmm14
    movsd const_06(%rip), %xmm20
    movsd %xmm12, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm21, %xmm14
    movsd const_03(%rip), %xmm20
    movsd %xmm13, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm21, %xmm14
    # normalization factor in xmm14
    
    movsd const_01(%rip), %xmm20
    mulsd %xmm11, %xmm20
    divsd %xmm14, %xmm20
    movsd %xmm10, %xmm21
    mulsd %xmm20, %xmm21
    
    movsd const_06(%rip), %xmm20
    mulsd %xmm12, %xmm20
    divsd %xmm14, %xmm20
    movsd %xmm9, %xmm22
    mulsd %xmm20, %xmm22
    addsd %xmm22, %xmm21
    
    movsd const_03(%rip), %xmm20
    mulsd %xmm13, %xmm20
    divsd %xmm14, %xmm20
    movsd %xmm19, %xmm22
    mulsd %xmm20, %xmm22
    addsd %xmm22, %xmm21
    # right-face value in xmm21
    
    # Compute left-face value
    # l0 = (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm0, %xmm20
    negsd %xmm20
    movsd const_five(%rip), %xmm22
    movsd %xmm1, %xmm23
    mulsd %xmm22, %xmm23
    addsd %xmm23, %xmm20
    movsd const_two(%rip), %xmm22
    movsd %xmm2, %xmm23
    mulsd %xmm22, %xmm23
    addsd %xmm23, %xmm20
    movsd const_six(%rip), %xmm22
    divsd %xmm22, %xmm20
    
    # l1 = (2*s1 + 5*s2 - s3) / 6
    movsd const_two(%rip), %xmm22
    movsd %xmm1, %xmm23
    mulsd %xmm22, %xmm23
    movsd const_five(%rip), %xmm22
    movsd %xmm2, %xmm24
    mulsd %xmm22, %xmm24
    addsd %xmm24, %xmm23
    subsd %xmm3, %xmm23
    movsd const_six(%rip), %xmm22
    divsd %xmm22, %xmm23
    
    # l2 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd const_11(%rip), %xmm22
    movsd %xmm2, %xmm24
    mulsd %xmm22, %xmm24
    movsd const_seven(%rip), %xmm22
    movsd %xmm3, %xmm25
    mulsd %xmm22, %xmm25
    subsd %xmm25, %xmm24
    movsd const_two(%rip), %xmm22
    movsd %xmm4, %xmm25
    mulsd %xmm22, %xmm25
    addsd %xmm25, %xmm24
    movsd const_six(%rip), %xmm22
    divsd %xmm22, %xmm24
    
    # Weights: 0.3 c1, 0.6 c2, 0.1 c3 normalized
    movsd const_03(%rip), %xmm22
    mulsd %xmm11, %xmm22
    movsd const_06(%rip), %xmm25
    movsd %xmm12, %xmm26
    mulsd %xmm25, %xmm26
    addsd %xmm26, %xmm22
    movsd const_01(%rip), %xmm25
    movsd %xmm13, %xmm26
    mulsd %xmm25, %xmm26
    addsd %xmm26, %xmm22
    # normalization factor in xmm22
    
    movsd const_03(%rip), %xmm25
    mulsd %xmm11, %xmm25
    divsd %xmm22, %xmm25
    movsd %xmm20, %xmm26
    mulsd %xmm25, %xmm26
    
    movsd const_06(%rip), %xmm25
    mulsd %xmm12, %xmm25
    divsd %xmm22, %xmm25
    movsd %xmm23, %xmm27
    mulsd %xmm25, %xmm27
    addsd %xmm27, %xmm26
    
    movsd const_01(%rip), %xmm25
    mulsd %xmm13, %xmm25
    divsd %xmm22, %xmm25
    movsd %xmm24, %xmm27
    mulsd %xmm25, %xmm27
    addsd %xmm27, %xmm26
    # left-face value in xmm26
    
    # Get flattening coefficient for cell c
    mov %r14, %rax
    add $1, %rax
    mov %rax, %rbx
    imul $8, %rbx
    movsd -112(%rbp, %rbx), %xmm25
    
    # Mix with cell value: value = coeff * value + (1 - coeff) * s2
    movsd const_one(%rip), %xmm27
    subsd %xmm25, %xmm27
    
    movsd %xmm25, %xmm28
    mulsd %xmm21, %xmm28
    movsd %xmm27, %xmm29
    movsd %xmm2, %xmm30
    mulsd %xmm29, %xmm30
    addsd %xmm30, %xmm28
    # right state in xmm28
    
    movsd %xmm25, %xmm29
    mulsd %xmm26, %xmm29
    movsd %xmm27, %xmm30
    movsd %xmm2, %xmm31
    mulsd %xmm30, %xmm31
    addsd %xmm31, %xmm29
    # left state in xmm29
    
    # Check if (right - s2) * (s2 - left) <= 0
    movsd %xmm28, %xmm30
    subsd %xmm2, %xmm30
    movsd %xmm2, %xmm31
    subsd %xmm29, %xmm31
    mulsd %xmm31, %xmm30
    
    xorpd %xmm31, %xmm31
    ucomisd %xmm31, %xmm30
    ja recon_both_s2
    
    # Use s2 for both
    movsd %xmm2, %xmm28
    movsd %xmm2, %xmm29
    jmp recon_store
    
recon_both_s2:
    
recon_store:
    # For density (v=0), ensure >= smalldens; for pressure (v=4), ensure >= smallpres
    cmp $0, %r15
    jne recon_check_pres
    
    movsd -48(%rbp), %xmm25
    maxsd %xmm25, %xmm28
    maxsd %xmm25, %xmm29
    
recon_check_pres:
    cmp $4, %r15
    jne recon_done_store
    
    movsd -56(%rbp), %xmm25
    maxsd %xmm25, %xmm28
    maxsd %xmm25, %xmm29
    
recon_done_store:
    # Store right state at left face c+1 (face c+1)
    # Store left state at right face c (also face c+1)
    # face index = c + 1
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    add -72(%rbp), %rax  # flux base
    mov %r15, %rbx
    imul $8, %rbx
    movsd %xmm28, (%rax, %rbx)
    movsd %xmm29, 8(%rax, %rbx)  # Store temporarily for both
    
    inc %r15
    jmp recon_var_loop
    
recon_var_done:
    inc %r14
    jmp reconstruction_loop
    
reconstruction_done:
    
    # Step 3: Riemann solver
    mov $0, %r12
    
riemann_loop:
    cmp %r13, %r12
    jg riemann_done
    
    # At face f, left state is right-face of cell f-1, right state is left-face of cell f
    # For now, use simplified flux calculation
    
    mov -72(%rbp), %r8
    imul $40, %r12
    add %r8, %rax  # flux base for face r12
    
    # Zero flux for now (simplified)
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    inc %r12
    jmp riemann_loop
    
riemann_done:
    
    # Step 4: Viscosity
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je viscosity_done
    
    mov $0, %r12
    
viscosity_loop:
    cmp %r13, %r12
    jg viscosity_done
    
    # Simplified viscosity (zero for now)
    
    inc %r12
    jmp viscosity_loop
    
viscosity_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret

.data
.align 8
const_zero: .double 0.0
const_one: .double 1.0
const_two: .double 2.0
const_three: .double 3.0
const_four: .double 4.0
const_five: .double 5.0
const_six: .double 6.0
const_seven: .double 7.0
const_11: .double 11.0
const_01: .double 0.1
const_03: .double 0.3
const_06: .double 0.6
const_025: .double 0.25
const_010: .double 0.10
const_050: .double 0.50
const_075: .double 0.75
const_085: .double 0.85
const_13_12: .double 1.083333333333
tiny_const: .double 1.0e-99
tiny_const2: .double 1.0e-36
cvmask: .quad 0x7FFFFFFFFFFFFFFF

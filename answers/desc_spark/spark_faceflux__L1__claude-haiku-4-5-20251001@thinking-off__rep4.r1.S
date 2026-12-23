# x86-64 assembly implementation of spark_faceflux

.section .rodata
.align 8
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_13_12: .double 1.0833333333
const_1_4: .double 0.25
const_1e_99: .double 1e-99
const_1e_36: .double 1e-36
const_1: .double 1.0
const_0: .double 0.0
const_2: .double 2.0
const_0p5: .double 0.5
const_2p5: .double 2.5
const_5_6: .double 0.833333333
const_7_6: .double 1.166666667
const_11_6: .double 1.833333333
d_right: .double 0.1, 0.6, 0.3
d_left: .double 0.3, 0.6, 0.1
const_6: .double 6.0
const_7: .double 7.0
const_11: .double 11.0
const_4: .double 4.0
const_3: .double 3.0

.text
.globl spark_faceflux
.align 16

spark_faceflux:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    mov %r8, -72(%rbp)
    
    # Allocate flat array space
    mov %rdi, %rax
    add $2, %rax
    imul $8, %rax
    mov %rsp, %r12
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, -80(%rbp)
    
    # Allocate left states space
    mov %rdi, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r13
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, -88(%rbp)
    
    # Allocate right states space
    mov %rdi, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r14
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, -96(%rbp)
    
    mov %rdi, %r15
    
    # ===== STEP 1: Compute flattening coefficients =====
    mov $-1, %r14
    
.L_flatten_loop:
    cmp %r15, %r14
    jg .L_flatten_done
    
    movsd (const_1), %xmm4
    
    mov %r14, %r12
    sub $1, %r12
    
.L_flatten_j_loop:
    cmp %r14, %r12
    jg .L_flatten_j_done
    add $1, %r12
    cmp %r14, %r12
    jle .L_flatten_j_body
    sub $1, %r12
    jmp .L_flatten_j_done
    
.L_flatten_j_body:
    # Get pressure values
    mov -16(%rbp), %rsi
    
    mov %r12, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm5
    
    mov %r12, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm6
    movsd 8(%rax), %xmm0
    movsd 40(%rax), %xmm15
    
    mov %r12, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm7
    
    movsd %xmm7, %xmm8
    subsd %xmm5, %xmm8
    andpd (const_1), %xmm8
    movsd %xmm8, %xmm9
    
    mov %r12, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm10
    
    mov %r12, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm11
    
    movsd %xmm11, %xmm12
    subsd %xmm10, %xmm12
    andpd (const_1), %xmm12
    
    movsd (const_1e_99), %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14
    
    movsd %xmm15, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm9, %xmm2
    divsd %xmm1, %xmm2
    
    mov %r12, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm3
    
    mov %r12, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm10
    
    # g calculation
    movsd (const_0p85), %xmm11
    subsd %xmm14, %xmm11
    movsd (const_0p1), %xmm13
    movsd (const_0p1), %xmm12
    subsd (const_0p75), %xmm12
    divsd %xmm12, %xmm11
    
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd (const_1), %xmm12
    minsd %xmm12, %xmm11
    movsd %xmm11, %xmm14
    
    comisd %xmm3, %xmm10
    jae .L_flatten_u_ge
    
    movsd (const_0p75), %xmm11
    subsd %xmm2, %xmm11
    movsd (const_0p5), %xmm12
    movsd (const_0p5), %xmm13
    subsd (const_0p25), %xmm13
    divsd %xmm13, %xmm11
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd (const_1), %xmm13
    minsd %xmm13, %xmm11
    maxsd %xmm11, %xmm14
    jmp .L_flatten_u_done
    
.L_flatten_u_ge:
    movsd (const_1), %xmm14
    
.L_flatten_u_done:
    minsd %xmm14, %xmm4
    
    add $1, %r12
    cmp $2, %r12
    jle .L_flatten_j_body
    
.L_flatten_j_done:
    mov -80(%rbp), %rsi
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rsi,%rax)
    
    add $1, %r14
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Compute face states =====
    mov $-1, %r14
    
.L_face_c_loop:
    cmp %r15, %r14
    jg .L_face_done
    
    mov $0, %r12
    
.L_face_k_loop:
    cmp $7, %r12
    jge .L_face_c_next
    
    # Get s0..s4
    mov -16(%rbp), %rsi
    mov %r14, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm0
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm1
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm2
    
    mov %r14, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm3
    
    mov %r14, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    subsd %xmm5, %xmm0
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm5
    movsd (const_13_12), %xmm8
    mulsd %xmm8, %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    addsd %xmm7, %xmm8
    addsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8
    movsd (const_1_4), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm5
    
    # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    subsd %xmm6, %xmm1
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd (const_13_12), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    movsd (const_1_4), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -104(%rbp)
    
    # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    subsd %xmm6, %xmm2
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    movsd (const_13_12), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    subsd %xmm7, %xmm2
    addsd %xmm4, %xmm2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    movsd (const_1_4), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd (const_1), %xmm7
    
    movsd %xmm5, -112(%rbp)
    movsd %xmm6, -120(%rbp)
    movsd %xmm7, -128(%rbp)
    
    # Restore s values
    mov -16(%rbp), %rsi
    mov %r14, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm0
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm1
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm2
    
    mov %r14, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm3
    
    mov %r14, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm4
    
    # Compute weights
    movsd -112(%rbp), %xmm5
    movsd -104(%rbp), %xmm6
    movsd -120(%rbp), %xmm7
    movsd -128(%rbp), %xmm8
    
    movsd (const_1e_36), %xmm9
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -136(%rbp)
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -144(%rbp)
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -152(%rbp)
    
    # Compute right state weights
    movsd -136(%rbp), %xmm5
    movsd -144(%rbp), %xmm6
    movsd -152(%rbp), %xmm7
    
    movsd (d_right), %xmm8
    movsd (d_right+8), %xmm9
    movsd (d_right+16), %xmm10
    
    movsd %xmm8, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm7, %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -160(%rbp)
    
    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -168(%rbp)
    
    movsd %xmm13, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -176(%rbp)
    
    # Compute right interpolation
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    movsd (const_7), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    movsd (const_11), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd (const_6), %xmm6
    divsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)
    
    movsd (const_1), %xmm5
    subsd %xmm1, %xmm5
    movsd (const_5), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    movsd (const_6), %xmm6
    divsd %xmm6, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)
    
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd (const_5), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    subsd %xmm4, %xmm5
    movsd (const_6), %xmm6
    divsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)
    
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5
    movsd %xmm5, -208(%rbp)
    
    # Compute left state weights
    movsd (d_left), %xmm8
    movsd (d_left+8), %xmm9
    movsd (d_left+16), %xmm10
    
    movsd %xmm8, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm7, %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -160(%rbp)
    
    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -168(%rbp)
    
    movsd %xmm13, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -176(%rbp)
    
    # Compute left interpolation
    movsd (const_1), %xmm5
    subsd %xmm0, %xmm5
    movsd (const_5), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    movsd (const_6), %xmm6
    divsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)
    
    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    movsd (const_5), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    subsd %xmm3, %xmm5
    movsd (const_6), %xmm6
    divsd %xmm6, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)
    
    movsd (const_11), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd (const_7), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm5
    addsd %xmm5, %xmm6
    addsd %xmm5, %xmm6
    movsd (const_6), %xmm5
    divsd %xmm5, %xmm6
    movsd -176(%rbp), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -200(%rbp)
    
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5
    movsd %xmm5, -216(%rbp)
    
    # Apply flattening
    mov -80(%rbp), %rsi
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%rsi,%rax), %xmm5
    
    movsd -208(%rbp), %xmm6
    movsd -216(%rbp), %xmm7
    movsd %xmm2, %xmm8
    
    movsd (const_1), %xmm9
    subsd %xmm5, %xmm9
    
    movsd %xmm6, %xmm10
    subsd %xmm8, %xmm10
    mulsd %xmm5, %xmm10
    
    movsd %xmm8, %xmm11
    subsd %xmm7, %xmm11
    mulsd %xmm5, %xmm11
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm10
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    
    movsd %xmm10, %xmm6
    movsd %xmm11, %xmm7
    
    # Monotonicity check
    movsd %xmm6, %xmm10
    subsd %xmm8, %xmm10
    movsd %xmm8, %xmm11
    subsd %xmm7, %xmm11
    mulsd %xmm11, %xmm10
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja .L_face_monotone_ok
    
    movsd %xmm8, %xmm6
    movsd %xmm8, %xmm7
    
.L_face_monotone_ok:
    # Store right and left
    mov -88(%rbp), %rsi
    mov -96(%rbp), %rdi
    
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    
    movsd %xmm6, (%rdi,%rax)
    movsd %xmm7, (%rsi,%rax)
    
    add $1, %r12
    jmp .L_face_k_loop
    
.L_face_c_next:
    # Enforce min densities and pressures
    mov -88(%rbp), %rsi
    mov -96(%rbp), %rdi
    
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd -48(%rbp), %xmm5
    movsd (%rdi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rax)
    movsd (%rsi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%rax)
    
    movsd -56(%rbp), %xmm5
    mov %rax, %rbx
    add $32, %rbx
    movsd (%rdi,%rbx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rbx)
    movsd (%rsi,%rbx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%rbx)
    
    add $1, %r14
    jmp .L_face_c_loop
    
.L_face_done:
    
    # ===== STEP 3 & 4: Riemann and viscosity =====
    mov $0, %r14
    
.L_riemann_loop:
    cmp %r15, %r14
    jg .L_riemann_done
    
    # Simplified: compute basic flux and add viscosity
    mov -16(%rbp), %rsi
    mov -88(%rbp), %r9
    mov -96(%rbp), %r10
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r10,%rax), %xmm0
    movsd 8(%r10,%rax), %xmm1
    movsd 32(%r10,%rax), %xmm4
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r9,%rax), %xmm5
    movsd 8(%r9,%rax), %xmm6
    movsd 32(%r9,%rax), %xmm7
    
    # F_L[0] = rho_L * u_L
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    
    # Store flux
    mov -72(%rbp), %rsi
    mov %r14, %rax
    imul $40, %rax
    movsd %xmm8, (%rsi,%rax)
    
    # Add viscous term
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd 8(%rax), %xmm9
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add -16(%rbp), %rax
    movsd 8(%rax), %xmm10
    
    movsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    subsd %xmm11, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    
    movsd -64(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    
    mov -72(%rbp), %rsi
    mov %r14, %rax
    imul $40, %rax
    movsd (%rsi,%rax), %xmm13
    addsd %xmm11, %xmm13
    movsd %xmm13, (%rsi,%rax)
    
    add $1, %r14
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # Cleanup
    mov %r12, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

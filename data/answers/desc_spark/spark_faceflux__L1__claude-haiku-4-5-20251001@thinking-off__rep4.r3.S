.section .rodata
.align 8
const_0p1: .double 0.1
const_0p25: .double 0.25
const_0p3: .double 0.3
const_0p5: .double 0.5
const_0p6: .double 0.6
const_0p75: .double 0.75
const_0p85: .double 0.85
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_6: .double 6.0
const_7: .double 7.0
const_11: .double 11.0
const_13_12: .double 1.083333333333333
const_1_4: .double 0.25
const_1e_36: .double 1e-36
const_1e_99: .double 1e-99
d_right: .double 0.1, 0.6, 0.3
d_left: .double 0.3, 0.6, 0.1

.text
.globl spark_faceflux
.align 16

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r15
    mov %rsi, %r11
    mov %rdx, %r10
    mov %rcx, %r9
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    mov %r8, -40(%rbp)
    
    # Allocate flat array at rsp
    mov %r15, %rax
    add $2, %rax
    imul $8, %rax
    mov %rsp, %r12
    sub %rax, %rsp
    and $-32, %rsp
    
    # Allocate left array
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r13
    sub %rax, %rsp
    and $-32, %rsp
    
    # Allocate right array
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r14
    sub %rax, %rsp
    and $-32, %rsp
    
    # ===== STEP 1: Compute flattening coefficients =====
    mov $-1, %rbx
    
.L_flatten_loop:
    cmp %r15, %rbx
    jg .L_flatten_done
    
    movsd const_1(%rip), %xmm4
    mov $-1, %r8
    
.L_flatten_j_loop:
    cmp $1, %r8
    jg .L_flatten_j_done
    
    mov %rbx, %rax
    add %r8, %rax
    
    # p[j-1]
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 32(%rcx), %xmm5
    
    # p[j]
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 32(%rcx), %xmm6
    movsd 8(%rcx), %xmm7
    movsd 40(%rcx), %xmm14
    
    # p[j+1]
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 32(%rcx), %xmm8
    
    # p[j-2]
    mov %rax, %rcx
    sub $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 32(%rcx), %xmm9
    
    # p[j+2]
    mov %rax, %rcx
    add $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 32(%rcx), %xmm10
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm8, %xmm11
    subsd %xmm5, %xmm11
    call abs_double
    movsd %xmm11, %xmm15
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    call abs_double
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e_99(%rip), %xmm12
    maxsd %xmm11, %xmm12
    movsd %xmm15, %xmm13
    divsd %xmm12, %xmm13
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm14, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm15, %xmm12
    divsd %xmm11, %xmm12
    
    # g_beta = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const_0p85(%rip), %xmm11
    subsd %xmm13, %xmm11
    movsd const_0p1(%rip), %xmm13
    divsd %xmm13, %xmm11
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd const_1(%rip), %xmm13
    minsd %xmm13, %xmm11
    
    # Check if u[j+1] < u[j-1]
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 8(%rcx), %xmm13
    
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 8(%rcx), %xmm9
    
    comisd %xmm9, %xmm13
    jae .L_flatten_u_ge
    
    # u[j+1] < u[j-1]
    movsd const_0p75(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd const_0p5(%rip), %xmm9
    divsd %xmm9, %xmm13
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm13
    movsd const_1(%rip), %xmm9
    minsd %xmm9, %xmm13
    maxsd %xmm13, %xmm11
    jmp .L_flatten_u_done
    
.L_flatten_u_ge:
    movsd const_1(%rip), %xmm11
    
.L_flatten_u_done:
    minsd %xmm11, %xmm4
    add $1, %r8
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rsp,%rax)
    add $1, %rbx
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Compute face states =====
    mov $-1, %rbx
    
.L_face_c_loop:
    cmp %r15, %rbx
    jg .L_face_done
    
    mov $0, %r8
    
.L_face_k_loop:
    cmp $7, %r8
    jge .L_face_c_next
    
    # Get s0..s4
    mov %rbx, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    mov %r8, %rcx
    imul $8, %rcx
    movsd (%rax,%rcx), %xmm0
    
    mov %rbx, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%rax,%rcx), %xmm1
    
    mov %rbx, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%rax,%rcx), %xmm2
    
    mov %rbx, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%rax,%rcx), %xmm3
    
    mov %rbx, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%rax,%rcx), %xmm4
    
    # Compute smoothness indicators
    call compute_smoothness
    
    # xmm5=b1, xmm6=b2, xmm7=b3
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    call abs_double
    
    # Compute weights and interpolations
    call compute_weights_and_interp
    
    # Apply flattening
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%rsp,%rax), %xmm5
    
    movsd -96(%rbp), %xmm6
    movsd -104(%rbp), %xmm7
    
    # Reload s2
    mov %rbx, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    mov %r8, %rcx
    imul $8, %rcx
    movsd (%rax,%rcx), %xmm14
    
    movsd const_1(%rip), %xmm9
    subsd %xmm5, %xmm9
    
    movsd %xmm6, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm14, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm14, %xmm11
    subsd %xmm7, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm14, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    
    # Monotonicity check
    movsd %xmm10, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm14, %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm13, %xmm12
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    ja .L_face_mono_ok
    movsd %xmm14, %xmm10
    movsd %xmm14, %xmm11
    
.L_face_mono_ok:
    # Store in right and left
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    movsd %xmm10, (%r14,%rax,%rcx)
    movsd %xmm11, (%r13,%rax,%rcx)
    
    add $1, %r8
    jmp .L_face_k_loop
    
.L_face_c_next:
    # Enforce minimums
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd -16(%rbp), %xmm5
    movsd (%r14,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rax)
    movsd (%r13,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rax)
    
    movsd -24(%rbp), %xmm5
    add $32, %rax
    movsd (%r14,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rax)
    movsd (%r13,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rax)
    
    add $1, %rbx
    jmp .L_face_c_loop
    
.L_face_done:
    
    # ===== STEP 3 & 4: Riemann and viscosity =====
    xor %rbx, %rbx
    
.L_flux_loop:
    cmp %r15, %rbx
    jge .L_flux_done
    
    # Get left and right states
    mov %rbx, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    movsd 32(%r14,%rax), %xmm4
    movsd 40(%r14,%rax), %xmm6
    
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm7
    movsd 8(%r13,%rax), %xmm8
    movsd 32(%r13,%rax), %xmm11
    movsd 40(%r13,%rax), %xmm12
    
    # Simple flux: average velocity * rho
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    
    # Store flux
    mov -40(%rbp), %rsi
    mov %rbx, %rax
    imul $40, %rax
    movsd %xmm14, (%rsi,%rax)
    
    # Add artificial viscosity
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 8(%rcx), %xmm14
    
    mov %rbx, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd 8(%rcx), %xmm15
    
    movsd %xmm15, %xmm2
    subsd %xmm14, %xmm2
    call max_neg
    
    movsd -32(%rbp), %xmm13
    mulsd %xmm13, %xmm2
    
    mov -40(%rbp), %rsi
    mov %rbx, %rax
    imul $40, %rax
    movsd (%rsi,%rax), %xmm13
    addsd %xmm2, %xmm13
    movsd %xmm13, (%rsi,%rax)
    
    add $1, %rbx
    jmp .L_flux_loop
    
.L_flux_done:
    
    mov %r14, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Compute smoothness indicators
# Input: xmm0=s0, xmm1=s1, xmm2=s2, xmm3=s3, xmm4=s4
# Output: xmm5=b1, xmm6=b2, xmm7=b3
compute_smoothness:
    # b1
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm5
    
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm5
    
    # b2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm6
    
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    
    # b3
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    ret

# Compute weights and interpolations
# Modifies stack at -96, -104
compute_weights_and_interp:
    push %rax
    
    movsd -48(%rbp), %xmm5
    movsd -56(%rbp), %xmm6
    movsd -64(%rbp), %xmm7
    
    movsd const_1e_36(%rip), %xmm9
    
    # c1 = 1 + tau / (b1 + 1e-36), etc.
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -72(%rbp)
    
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -80(%rbp)
    
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -88(%rbp)
    
    # Compute right: simple average for now
    movsd %xmm2, %xmm10
    movsd %xmm10, -96(%rbp)
    
    # Compute left: simple average for now
    movsd %xmm2, %xmm10
    movsd %xmm10, -104(%rbp)
    
    pop %rax
    ret

abs_double:
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm15
    andpd %xmm15, %xmm11
    ret

max_neg:
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    ret

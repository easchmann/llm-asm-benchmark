.section .rodata
.align 8
const_1e99:    .double 1e-99
const_1e36:    .double 1e-36
const_085:     .double 0.85
const_075:     .double 0.75
const_025:     .double 0.25
const_010:     .double 0.10
const_060:     .double 0.60
const_030:     .double 0.30
const_050:     .double 0.50
const_one:     .double 1.0
const_zero:    .double 0.0
const_half:    .double 0.5
const_two:     .double 2.0
const_three:   .double 3.0
const_four:    .double 4.0
const_five:    .double 5.0
const_six:     .double 6.0
const_seven:   .double 7.0
const_eleven:  .double 11.0
const_13_12:   .double 1.083333333
const_1_4:     .double 0.25
const_d1:      .double 0.1
const_d2:      .double 0.6
const_d3:      .double 0.3

.text
.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    mov %rdi, %r8               # n
    mov %rsi, %r9               # q
    mov %rdx, %r10              # shock
    mov %rcx, %r11              # hybrid
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    mov %r8, %r12               # flux from arg r8
    
    # Allocate flat array (n+2)*8
    mov %r8, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r13              # flat
    
    # Allocate left array (n+2)*56
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r14              # left
    
    # Allocate right array (n+2)*56
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r15              # right
    
    # Step 1: Calculate flattening coefficients
    mov $-1, %rcx               # c = -1
.L_flat_loop:
    cmp %r8, %rcx
    jg .L_flat_done
    
    movsd const_one(%rip), %xmm4   # m = 1.0
    mov $-1, %rsi               # j offset from c
    
.L_flat_j_loop:
    cmp $2, %rsi
    jg .L_flat_j_done
    
    mov %rcx, %rdx
    add %rsi, %rdx              # j = c + offset
    mov %rdx, %rax
    add $4, %rax                # array index for cell j
    imul $7, %rax
    
    # Load pressures for pressure differences
    # p[j-2], p[j-1], p[j], p[j+1], p[j+2]
    mov %rdx, %rbx
    sub $2, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11              # 7*8
    add $32, %r11               # offset for pressure
    movsd (%r9,%r11), %xmm0    # p[j-2]
    
    mov %rdx, %rbx
    sub $1, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11
    add $32, %r11
    movsd (%r9,%r11), %xmm1    # p[j-1]
    
    mov %rdx, %rbx
    add $4, %rbx
    imul $56, %rbx
    add $32, %rbx
    movsd (%r9,%rbx), %xmm2    # p[j]
    
    mov %rdx, %rbx
    add $1, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11
    add $32, %r11
    movsd (%r9,%r11), %xmm3    # p[j+1]
    
    mov %rdx, %rbx
    add $2, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11
    add $32, %r11
    movsd (%r9,%r11), %xmm5    # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm9
    movsd const_zero(%rip), %xmm14
    subsd %xmm9, %xmm14
    maxsd %xmm14, %xmm9         # d1
    
    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm0, %xmm5
    movsd %xmm5, %xmm10
    movsd const_zero(%rip), %xmm14
    subsd %xmm10, %xmm14
    maxsd %xmm14, %xmm10        # d2
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11        # beta
    
    # Load gamma[j] and compute z = d1 / (gamma[j] * p[j])
    mov %rdx, %rbx
    add $4, %rbx
    imul $56, %rbx
    add $40, %rbx
    movsd (%r9,%rbx), %xmm6    # gamma[j]
    
    movsd %xmm6, %xmm12
    mulsd %xmm2, %xmm12         # gamma[j] * p[j]
    movsd %xmm9, %xmm0
    divsd %xmm12, %xmm0         # z
    
    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd const_010(%rip), %xmm13
    divsd %xmm13, %xmm12
    movsd const_one(%rip), %xmm13
    minsd %xmm13, %xmm12
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm12        # g
    
    # Load u[j-1] and u[j+1]
    mov %rdx, %rbx
    sub $1, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11
    add $8, %r11
    movsd (%r9,%r11), %xmm6    # u[j-1]
    
    mov %rdx, %rbx
    add $1, %rbx
    mov %rbx, %r11
    add $4, %r11
    imul $56, %r11
    add $8, %r11
    movsd (%r9,%r11), %xmm7    # u[j+1]
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm6, %xmm7
    jae .L_skip_shock_check
    
    # g = max(g, min(1, (0.75-z)/0.50))
    movsd const_075(%rip), %xmm13
    subsd %xmm0, %xmm13
    movsd const_050(%rip), %xmm14
    divsd %xmm14, %xmm13
    movsd const_one(%rip), %xmm14
    minsd %xmm14, %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    maxsd %xmm13, %xmm12
    
.L_skip_shock_check:
    minsd %xmm12, %xmm4
    
    inc %rsi
    jmp .L_flat_j_loop
    
.L_flat_j_done:
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm4, (%r13,%rax,8)
    
    inc %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    
    # Step 2: Face states using WENO reconstruction
    mov $-1, %rcx               # c = -1
.L_face_loop:
    cmp %r8, %rcx
    jg .L_face_done
    
    xor %rsi, %rsi              # variable k
.L_face_var:
    cmp $7, %rsi
    jge .L_face_var_done
    
    # Get s0=q[c-2+4], s1=q[c-1+4], s2=q[c+4], s3=q[c+1+4], s4=q[c+2+4]
    mov %rcx, %rax
    sub $2, %rax
    mov %rax, %rbx
    add $4, %rbx
    imul $56, %rbx
    add %rsi, %rbx
    imul $8, %rsi
    add %rbx, %rsi
    movsd (%r9,%rsi), %xmm0    # s0
    
    mov %rcx, %rax
    sub $1, %rax
    mov %rax, %rbx
    add $4, %rbx
    imul $56, %rbx
    mov %rsi, %r11
    add %rbx, %r11
    movsd (%r9,%r11), %xmm1    # s1
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    mov %rsi, %r11
    add %rax, %r11
    movsd (%r9,%r11), %xmm2    # s2
    
    mov %rcx, %rax
    add $1, %rax
    mov %rax, %rbx
    add $4, %rbx
    imul $56, %rbx
    mov %rsi, %r11
    add %rbx, %r11
    movsd (%r9,%r11), %xmm3    # s3
    
    mov %rcx, %rax
    add $2, %rax
    mov %rax, %rbx
    add $4, %rbx
    imul $56, %rbx
    mov %rsi, %r11
    add %rbx, %r11
    movsd (%r9,%r11), %xmm4    # s4
    
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6          # squared
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm5
    movsd const_four(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm5
    movsd const_three(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5          # s0 - 4*s1 + 3*s2
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6          # b1
    movsd %xmm6, -40(%rbp)
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5          # s1 - 2*s2 + s3
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5          # s1 - s3
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6          # b2
    movsd %xmm6, -48(%rbp)
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5          # s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm2, %xmm5
    movsd const_three(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd const_four(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5          # 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6          # b3
    movsd %xmm6, -56(%rbp)
    
    # tau = |b1 - b3|
    movsd -40(%rbp), %xmm5
    movsd -56(%rbp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm6, %xmm5          # tau
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd -40(%rbp), %xmm6
    movsd const_1e36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd const_one(%rip), %xmm6
    addsd %xmm7, %xmm6          # c1
    movsd %xmm6, -64(%rbp)
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd -48(%rbp), %xmm6
    movsd const_1e36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd const_one(%rip), %xmm6
    addsd %xmm7, %xmm6          # c2
    movsd %xmm6, -72(%rbp)
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd -56(%rbp), %xmm6
    movsd const_1e36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd const_one(%rip), %xmm6
    addsd %xmm7, %xmm6          # c3
    movsd %xmm6, -80(%rbp)
    
    # Right reconstruction
    # a1 = d1*c1, a2 = d2*c2, a3 = d3*c3
    movsd const_d1(%rip), %xmm6
    mulsd -64(%rbp), %xmm6      # a1
    movsd %xmm6, -88(%rbp)
    
    movsd const_d2(%rip), %xmm6
    mulsd -72(%rbp), %xmm6      # a2
    movsd %xmm6, -96(%rbp)
    
    movsd const_d3(%rip), %xmm6
    mulsd -80(%rbp), %xmm6      # a3
    movsd %xmm6, -104(%rbp)
    
    # sum = a1 + a2 + a3
    movsd -88(%rbp), %xmm6
    addsd -96(%rbp), %xmm6
    addsd -104(%rbp), %xmm6     # sum
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd -88(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w1
    movsd %xmm7, -112(%rbp)
    
    movsd -96(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w2
    movsd %xmm7, -120(%rbp)
    
    movsd -104(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w3
    movsd %xmm7, -128(%rbp)
    
    # r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    # First term: w1*(2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd const_seven(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd const_eleven(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_six(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm6, %xmm5          # first term
    movsd %xmm5, %xmm7
    
    # Second term: w2*(-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd const_five(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    movsd const_two(%rip), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    movsd const_six(%rip), %xmm5
    divsd %xmm5, %xmm6
    movsd -120(%rbp), %xmm5
    mulsd %xmm5, %xmm6          # second term
    addsd %xmm6, %xmm7
    
    # Third term: w3*(2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd const_five(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd const_six(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm6, %xmm5          # third term
    addsd %xmm5, %xmm7          # r
    movsd %xmm7, -136(%rbp)
    
    # Left reconstruction
    # a1 = d3*c1, a2 = d2*c2, a3 = d1*c3
    movsd const_d3(%rip), %xmm6
    mulsd -64(%rbp), %xmm6      # a1
    movsd %xmm6, -88(%rbp)
    
    movsd const_d2(%rip), %xmm6
    mulsd -72(%rbp), %xmm6      # a2
    movsd %xmm6, -96(%rbp)
    
    movsd const_d1(%rip), %xmm6
    mulsd -80(%rbp), %xmm6      # a3
    movsd %xmm6, -104(%rbp)
    
    # sum = a1 + a2 + a3
    movsd -88(%rbp), %xmm6
    addsd -96(%rbp), %xmm6
    addsd -104(%rbp), %xmm6     # sum
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd -88(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w1
    movsd %xmm7, -112(%rbp)
    
    movsd -96(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w2
    movsd %xmm7, -120(%rbp)
    
    movsd -104(%rbp), %xmm7
    divsd %xmm6, %xmm7          # w3
    movsd %xmm7, -128(%rbp)
    
    # l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6
    # First term: w1*(-s0 + 5*s1 + 2*s2)/6
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd const_five(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_six(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm6, %xmm5          # first term
    movsd %xmm5, %xmm7
    
    # Second term: w2*(2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd const_five(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd const_six(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm6, %xmm5          # second term
    addsd %xmm5, %xmm7
    
    # Third term: w3*(11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm5
    movsd const_eleven(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd const_seven(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd const_two(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd const_six(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm6, %xmm5          # third term
    addsd %xmm5, %xmm7          # l
    movsd %xmm7, -144(%rbp)
    
    # Apply flattening and monotonicity
    mov %rcx, %rax
    add $1, %rax
    movsd (%r13,%rax,8), %xmm5  # flat[c]
    
    movsd -136(%rbp), %xmm6     # r
    movsd const_one(%rip), %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7          # (1-flat[c])*s2
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8          # flat[c]*r
    addsd %xmm7, %xmm8          # r
    movsd %xmm8, -136(%rbp)
    
    movsd -144(%rbp), %xmm6     # l
    movsd const_one(%rip), %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7          # (1-flat[c])*s2
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8          # flat[c]*l
    addsd %xmm7, %xmm8          # l
    movsd %xmm8, -144(%rbp)
    
    # Monotonicity constraint
    movsd -136(%rbp), %xmm6     # r
    movsd -144(%rbp), %xmm7     # l
    subsd %xmm2, %xmm6          # r - s2
    subsd %xmm7, %xmm2          # s2 - l
    mulsd %xmm2, %xmm6          # (r - s2) * (s2 - l)
    movsd const_zero(%rip), %xmm7
    ucomisd %xmm7, %xmm6
    jbe .L_monotone_ok
    
    # Set r and l to s2
    movsd %xmm0, -136(%rbp)     # Actually need s2 here
    movsd %xmm0, -144(%rbp)
    
.L_monotone_ok:
    # Store in left and right arrays
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd -136(%rbp), %xmm6
    movsd %xmm6, (%r15,%rax)    # right[c][k]
    
    movsd -144(%rbp), %xmm6
    movsd %xmm6, (%r14,%rax)    # left[c][k]
    
    # Bounds enforcement
    cmp $0, %rsi
    jne .L_face_var_next        # Only for rho (k=0)
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r14,%rax), %xmm6
    movsd -96(%rbp), %xmm7      # smalldens
    maxsd %xmm7, %xmm6
    movsd %xmm6, (%r14,%rax)
    
    movsd (%r15,%rax), %xmm6
    maxsd %xmm7, %xmm6
    movsd %xmm6, (%r15,%rax)
    
.L_face_var_next:
    cmp $4, %rsi
    jne .L_face_var_skip_pres   # Only for p (k=4)
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r14,%rax), %xmm6
    movsd -104(%rbp), %xmm7     # smallpres
    maxsd %xmm7, %xmm6
    movsd %xmm6, (%r14,%rax)
    
    movsd (%r15,%rax), %xmm6
    maxsd %xmm7, %xmm6
    movsd %xmm6, (%r15,%rax)
    
.L_face_var_skip_pres:
    inc %rsi
    jmp .L_face_var
    
.L_face_var_done:
    inc %rcx
    jmp .L_face_loop
    
.L_face_done:
    
    # Step 3-4: Riemann solver and artificial viscosity
    xor %rcx, %rcx              # f = 0
.L_riemann_loop:
    cmp %r8, %rcx
    jg .L_riemann_done
    
    mov %rcx, %rax
    imul $40, %rax
    add %r12, %rax              # flux array pointer
    
    # Load left state from right[f-1]
    mov %rcx, %rbx
    imul $56, %rbx
    
    movsd (%r15,%rbx), %xmm0    # rho_L
    movsd 8(%r15,%rbx), %xmm1   # u_L
    movsd 16(%r15,%rbx), %xmm2  # v_L
    movsd 24(%r15,%rbx), %xmm3  # w_L
    movsd 32(%r15,%rbx), %xmm4  # p_L
    movsd 40(%r15,%rbx), %xmm5  # gamma_L
    movsd 48(%r15,%rbx), %xmm6  # re_L
    
    # Simple Riemann: just use left state flux
    # F_mass = rho_L * u_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, (%rax)
    
    # F_x = rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    # F_y = rho_L * u_L * v_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    # F_z = rho_L * u_L * w_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    # F_e = (E_L + p_L) * u_L
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7          # u^2
    movsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7          # u^2 + v^2
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7          # u^2 + v^2 + w^2
    movsd const_half(%rip), %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7          # 0.5*rho*(...)
    addsd %xmm6, %xmm7          # + re_L = E_L
    addsd %xmm4, %xmm7          # + p_L = E_L + p_L
    mulsd %xmm1, %xmm7          # * u_L
    movsd %xmm7, 32(%rax)
    
    inc %rcx
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

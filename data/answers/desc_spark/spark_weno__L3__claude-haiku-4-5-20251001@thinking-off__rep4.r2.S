.text
.globl spark_weno

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp

    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8 = qp
    
    mov %rdi, %r12               # r12 = n
    mov %rsi, %r13               # r13 = q
    mov %rdx, %r14               # r14 = flat
    movsd %xmm0, -8(%rbp)        # store smalldens
    movsd %xmm1, -16(%rbp)       # store smallpres
    mov %rcx, %r15               # r15 = qm
    mov %r8, %rbx                # rbx = qp
    
    # Loop over cells i from 0 to n-1
    xor %r10, %r10               # r10 = i
    
.cell_loop:
    cmp %r12, %r10
    jge .done
    
    # For each variable v from 0 to 6
    xor %r11, %r11               # r11 = v
    
.var_loop:
    cmp $7, %r11
    jge .next_cell
    
    # Get indices for cells i-2 to i+2
    # q layout: 7*(i+2)+v for cell i
    mov %r10, %rax
    add $2, %rax                 # offset for cell i
    mov %rax, %rcx
    sub $2, %rcx                 # cell i-2
    imul $56, %rcx               # 7*8 bytes
    add %r13, %rcx               # address of cell i-2
    
    # Load s0, s1, s2, s3, s4 for variable v
    movsd (%rcx, %r11, 8), %xmm2 # s0
    movsd 56(%rcx, %r11, 8), %xmm3 # s1
    movsd 112(%rcx, %r11, 8), %xmm4 # s2
    movsd 168(%rcx, %r11, 8), %xmm5 # s3
    movsd 224(%rcx, %r11, 8), %xmm6 # s4
    
    # Compute smoothness indicators
    # b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    
    # s0 - 2*s1 + s2
    movapd %xmm2, %xmm9         # xmm9 = s0
    mov $2, %rax
    cvtsi2sd %rax, %xmm10
    movapd %xmm3, %xmm11        # xmm11 = s1
    mulsd %xmm10, %xmm11        # xmm11 = 2*s1
    subsd %xmm11, %xmm9         # xmm9 = s0 - 2*s1
    addsd %xmm4, %xmm9          # xmm9 = s0 - 2*s1 + s2
    movapd %xmm9, %xmm10
    mulsd %xmm10, %xmm9         # xmm9 = (s0 - 2*s1 + s2)^2
    
    # Load 13.0/12.0 as double
    mov $0x403051EB851EB852, %rax
    movq %rax, %xmm10
    mulsd %xmm10, %xmm9         # first term of b1
    
    # Reload s1, s2 and compute second term
    movsd 56(%rcx, %r11, 8), %xmm11 # s1
    movsd 112(%rcx, %r11, 8), %xmm12 # s2
    movapd %xmm2, %xmm0         # xmm0 = s0
    mov $4, %rax
    cvtsi2sd %rax, %xmm10
    mulsd %xmm10, %xmm11        # xmm11 = 4*s1
    subsd %xmm11, %xmm0         # xmm0 = s0 - 4*s1
    mov $3, %rax
    cvtsi2sd %rax, %xmm10
    mulsd %xmm10, %xmm12        # xmm12 = 3*s2
    addsd %xmm12, %xmm0         # xmm0 = s0 - 4*s1 + 3*s2
    movapd %xmm0, %xmm10
    mulsd %xmm10, %xmm0         # xmm0 = (s0 - 4*s1 + 3*s2)^2
    
    # Load 0.25 as double
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm10
    mulsd %xmm10, %xmm0         # second term of b1
    
    addsd %xmm0, %xmm9          # xmm9 = b1
    
    # Store b1
    movsd %xmm9, -32(%rbp)
    
    # b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd 56(%rcx, %r11, 8), %xmm3  # s1
    movsd 112(%rcx, %r11, 8), %xmm4 # s2
    movsd 168(%rcx, %r11, 8), %xmm5 # s3
    
    movapd %xmm3, %xmm1         # xmm1 = s1
    mov $2, %rax
    cvtsi2sd %rax, %xmm10
    mulsd %xmm10, %xmm4         # xmm4 = 2*s2
    subsd %xmm4, %xmm1          # xmm1 = s1 - 2*s2
    addsd %xmm5, %xmm1          # xmm1 = s1 - 2*s2 + s3
    movapd %xmm1, %xmm7
    mulsd %xmm7, %xmm1          # xmm1 = (s1 - 2*s2 + s3)^2
    
    mov $0x403051EB851EB852, %rax
    movq %rax, %xmm10
    mulsd %xmm10, %xmm1         # first term of b2
    
    # s1 - s3
    movsd 56(%rcx, %r11, 8), %xmm3  # reload s1
    movsd 168(%rcx, %r11, 8), %xmm5 # reload s3
    movapd %xmm3, %xmm10        # xmm10 = s1
    subsd %xmm5, %xmm10         # xmm10 = s1 - s3
    movapd %xmm10, %xmm7
    mulsd %xmm7, %xmm10         # xmm10 = (s1 - s3)^2
    
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm7
    mulsd %xmm7, %xmm10         # second term of b2
    
    addsd %xmm10, %xmm1         # xmm1 = b2
    
    # Store b2
    movsd %xmm1, -40(%rbp)
    
    # b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd 112(%rcx, %r11, 8), %xmm4 # s2
    movsd 168(%rcx, %r11, 8), %xmm5 # s3
    movsd 224(%rcx, %r11, 8), %xmm6 # s4
    
    movapd %xmm4, %xmm9         # xmm9 = s2
    mov $2, %rax
    cvtsi2sd %rax, %xmm10
    movapd %xmm5, %xmm11        # xmm11 = s3
    mulsd %xmm10, %xmm11        # xmm11 = 2*s3
    subsd %xmm11, %xmm9         # xmm9 = s2 - 2*s3
    addsd %xmm6, %xmm9          # xmm9 = s2 - 2*s3 + s4
    movapd %xmm9, %xmm7
    mulsd %xmm7, %xmm9          # xmm9 = (s2 - 2*s3 + s4)^2
    
    mov $0x403051EB851EB852, %rax
    movq %rax, %xmm10
    mulsd %xmm10, %xmm9         # first term of b3
    
    # 3*s2 - 4*s3 + s4
    mov $3, %rax
    cvtsi2sd %rax, %xmm10
    movapd %xmm4, %xmm12        # xmm12 = s2
    mulsd %xmm10, %xmm12        # xmm12 = 3*s2
    mov $4, %rax
    cvtsi2sd %rax, %xmm10
    movapd %xmm5, %xmm11        # xmm11 = s3
    mulsd %xmm10, %xmm11        # xmm11 = 4*s3
    subsd %xmm11, %xmm12        # xmm12 = 3*s2 - 4*s3
    addsd %xmm6, %xmm12         # xmm12 = 3*s2 - 4*s3 + s4
    movapd %xmm12, %xmm7
    mulsd %xmm7, %xmm12         # xmm12 = (3*s2 - 4*s3 + s4)^2
    
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm7
    mulsd %xmm7, %xmm12         # second term of b3
    
    addsd %xmm12, %xmm9         # xmm9 = b3
    
    # Store b3
    movsd %xmm9, -48(%rbp)
    
    # Compute tau = |b1 - b3|
    movsd -32(%rbp), %xmm1      # b1
    movsd -48(%rbp), %xmm9      # b3
    subsd %xmm9, %xmm1          # xmm1 = b1 - b3
    
    # Take absolute value
    mov $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    andpd %xmm0, %xmm1
    
    movsd %xmm1, -56(%rbp)       # store tau
    
    # Compute c_k = 1 + tau / (b_k + 1e-36)
    # 1e-36 in IEEE 754 double: 0x34B4A7E8FA7FE6C3
    mov $0x34B4A7E8FA7FE6C3, %rax
    movq %rax, %xmm0
    movsd -32(%rbp), %xmm1      # b1
    addsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm9      # tau
    mov $0x3FF0000000000000, %rax  # 1.0
    movq %rax, %xmm10
    movapd %xmm9, %xmm7
    divsd %xmm1, %xmm7
    addsd %xmm10, %xmm7         # c1 = 1 + tau/(b1 + eps)
    movsd %xmm7, -64(%rbp)
    
    mov $0x34B4A7E8FA7FE6C3, %rax
    movq %rax, %xmm0
    movsd -40(%rbp), %xmm1      # b2
    addsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm9      # tau
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm10
    movapd %xmm9, %xmm7
    divsd %xmm1, %xmm7
    addsd %xmm10, %xmm7         # c2 = 1 + tau/(b2 + eps)
    movsd %xmm7, -72(%rbp)
    
    mov $0x34B4A7E8FA7FE6C3, %rax
    movq %rax, %xmm0
    movsd -48(%rbp), %xmm1      # b3
    addsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm9      # tau
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm10
    movapd %xmm9, %xmm7
    divsd %xmm1, %xmm7
    addsd %xmm10, %xmm7         # c3 = 1 + tau/(b3 + eps)
    movsd %xmm7, -80(%rbp)
    
    # Reload stencil values
    movsd (%rcx, %r11, 8), %xmm2 # s0
    movsd 56(%rcx, %r11, 8), %xmm3 # s1
    movsd 112(%rcx, %r11, 8), %xmm4 # s2 (cell value)
    movsd 168(%rcx, %r11, 8), %xmm5 # s3
    movsd 224(%rcx, %r11, 8), %xmm6 # s4
    
    # Right face candidates
    # p1 = (2 s0 - 7 s1 + 11 s2) / 6
    mov $2, %rax
    cvtsi2sd %rax, %xmm7
    mulsd %xmm2, %xmm7          # xmm7 = 2*s0
    mov $7, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm3, %xmm8          # xmm8 = 7*s1
    subsd %xmm8, %xmm7          # xmm7 = 2*s0 - 7*s1
    mov $11, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm4, %xmm8          # xmm8 = 11*s2
    addsd %xmm8, %xmm7          # xmm7 = 2*s0 - 7*s1 + 11*s2
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = p1
    movsd %xmm7, -88(%rbp)
    
    # p2 = (-s1 + 5 s2 + 2 s3) / 6
    mov $0xBFF0000000000000, %rax  # -1.0
    movq %rax, %xmm7
    mulsd %xmm3, %xmm7          # xmm7 = -s1
    mov $5, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm4, %xmm8          # xmm8 = 5*s2
    addsd %xmm8, %xmm7          # xmm7 = -s1 + 5*s2
    mov $2, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm5, %xmm8          # xmm8 = 2*s3
    addsd %xmm8, %xmm7          # xmm7 = -s1 + 5*s2 + 2*s3
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = p2
    movsd %xmm7, -96(%rbp)
    
    # p3 = (2 s2 + 5 s3 - s4) / 6
    mov $2, %rax
    cvtsi2sd %rax, %xmm7
    mulsd %xmm4, %xmm7          # xmm7 = 2*s2
    mov $5, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm5, %xmm8          # xmm8 = 5*s3
    addsd %xmm8, %xmm7          # xmm7 = 2*s2 + 5*s3
    subsd %xmm6, %xmm7          # xmm7 = 2*s2 + 5*s3 - s4
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = p3
    movsd %xmm7, -104(%rbp)
    
    # Left face candidates
    # q1 = (-s0 + 5 s1 + 2 s2) / 6
    mov $0xBFF0000000000000, %rax  # -1.0
    movq %rax, %xmm7
    mulsd %xmm2, %xmm7          # xmm7 = -s0
    mov $5, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm3, %xmm8          # xmm8 = 5*s1
    addsd %xmm8, %xmm7          # xmm7 = -s0 + 5*s1
    mov $2, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm4, %xmm8          # xmm8 = 2*s2
    addsd %xmm8, %xmm7          # xmm7 = -s0 + 5*s1 + 2*s2
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = q1
    movsd %xmm7, -112(%rbp)
    
    # q2 = (2 s1 + 5 s2 - s3) / 6
    mov $2, %rax
    cvtsi2sd %rax, %xmm7
    mulsd %xmm3, %xmm7          # xmm7 = 2*s1
    mov $5, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm4, %xmm8          # xmm8 = 5*s2
    addsd %xmm8, %xmm7          # xmm7 = 2*s1 + 5*s2
    subsd %xmm5, %xmm7          # xmm7 = 2*s1 + 5*s2 - s3
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = q2
    movsd %xmm7, -120(%rbp)
    
    # q3 = (11 s2 - 7 s3 + 2 s4) / 6
    mov $11, %rax
    cvtsi2sd %rax, %xmm7
    mulsd %xmm4, %xmm7          # xmm7 = 11*s2
    mov $7, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm5, %xmm8          # xmm8 = 7*s3
    subsd %xmm8, %xmm7          # xmm7 = 11*s2 - 7*s3
    mov $2, %rax
    cvtsi2sd %rax, %xmm8
    mulsd %xmm6, %xmm8          # xmm8 = 2*s4
    addsd %xmm8, %xmm7          # xmm7 = 11*s2 - 7*s3 + 2*s4
    mov $6, %rax
    cvtsi2sd %rax, %xmm8
    divsd %xmm8, %xmm7          # xmm7 = q3
    movsd %xmm7, -128(%rbp)
    
    # Compute weighted sums for right face
    # weights: 0.1*c1, 0.6*c2, 0.3*c3, normalized
    movsd -64(%rbp), %xmm0      # c1
    mov $0x3FB999999999999A, %rax  # 0.1
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0          # w1_unnorm = 0.1*c1
    
    movsd -72(%rbp), %xmm1      # c2
    mov $0x3FE3333333333333, %rax  # 0.6
    movq %rax, %xmm2
    mulsd %xmm2, %xmm1          # w2_unnorm = 0.6*c2
    
    movsd -80(%rbp), %xmm2      # c3
    mov $0x3FD3333333333333, %rax  # 0.3
    movq %rax, %xmm3
    mulsd %xmm3, %xmm2          # w3_unnorm = 0.3*c3
    
    # Sum for normalization
    movapd %xmm0, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7          # xmm7 = sum of unnormalized weights
    
    # Normalize weights
    divsd %xmm7, %xmm0          # w1
    divsd %xmm7, %xmm1          # w2
    divsd %xmm7, %xmm2          # w3
    
    # Compute right face value
    movsd -88(%rbp), %xmm3      # p1
    mulsd %xmm0, %xmm3          # w1 * p1
    
    movsd -96(%rbp), %xmm8      # p2
    mulsd %xmm1, %xmm8          # w2 * p2
    addsd %xmm8, %xmm3
    
    movsd -104(%rbp), %xmm8     # p3
    mulsd %xmm2, %xmm8          # w3 * p3
    addsd %xmm8, %xmm3          # xmm3 = right_face_weighted
    
    movsd %xmm3, -56(%rbp)       # temp store right face
    
    # Compute weighted sums for left face
    # weights: 0.3*c1, 0.6*c2, 0.1*c3, normalized
    movsd -64(%rbp), %xmm0      # c1
    mov $0x3FD3333333333333, %rax  # 0.3
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0          # w1_unnorm = 0.3*c1
    
    movsd -72(%rbp), %xmm1      # c2
    mov $0x3FE3333333333333, %rax  # 0.6
    movq %rax, %xmm2
    mulsd %xmm2, %xmm1          # w2_unnorm = 0.6*c2
    
    movsd -80(%rbp), %xmm2      # c3
    mov $0x3FB999999999999A, %rax  # 0.1
    movq %rax, %xmm3
    mulsd %xmm3, %xmm2          # w3_unnorm = 0.1*c3
    
    # Sum for normalization
    movapd %xmm0, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7          # xmm7 = sum of unnormalized weights
    
    # Normalize weights
    divsd %xmm7, %xmm0          # w1
    divsd %xmm7, %xmm1          # w2
    divsd %xmm7, %xmm2          # w3
    
    # Compute left face value
    movsd -112(%rbp), %xmm3     # q1
    mulsd %xmm0, %xmm3          # w1 * q1
    
    movsd -120(%rbp), %xmm8     # q2
    mulsd %xmm1, %xmm8          # w2 * q2
    addsd %xmm8, %xmm3
    
    movsd -128(%rbp), %xmm8     # q3
    mulsd %xmm2, %xmm8          # w3 * q3
    addsd %xmm8, %xmm3          # xmm3 = left_face_weighted
    
    movsd %xmm3, -64(%rbp)       # temp store left face
    
    # Mix with cell value using flat[i]
    movsd (%r14, %r10, 8), %xmm0 # flat[i]
    mov $0x3FF0000000000000, %rax  # 1.0
    movq %rax, %xmm1
    subsd %xmm0, %xmm1          # 1 - flat[i]
    
    movsd -56(%rbp), %xmm2      # right_face_weighted
    mulsd %xmm0, %xmm2          # flat[i] * right_face_weighted
    movsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3          # (1 - flat[i]) * s2
    addsd %xmm3, %xmm2          # mixed right face
    
    movsd -64(%rbp), %xmm3      # left_face_weighted
    mulsd %xmm0, %xmm3          # flat[i] * left_face_weighted
    movsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5          # (1 - flat[i]) * s2
    addsd %xmm5, %xmm3          # mixed left face
    
    # Check monotonicity: if (right - s2) * (s2 - left) <= 0, use s2 for both
    movsd -56(%rbp), %xmm8      # right_face_weighted
    subsd %xmm4, %xmm8          # right - s2
    
    movsd %xmm4, %xmm9
    movsd -64(%rbp), %xmm10     # left_face_weighted
    subsd %xmm10, %xmm9         # s2 - left
    
    mulsd %xmm9, %xmm8          # (right - s2) * (s2 - left)
    
    mov $0x0, %rax
    movq %rax, %xmm7            # 0.0
    comisd %xmm7, %xmm8
    jbe .use_s2_for_faces
    
    # Use mixed values
    jmp .apply_flats_continue
    
.use_s2_for_faces:
    movsd %xmm4, %xmm2
    movsd %xmm4, %xmm3
    
.apply_flats_continue:
    # Calculate output indices
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    # Store in qm and qp
    movsd %xmm3, (%r15, %rax, 8) # qm[7*i+v] = left_face
    movsd %xmm2, (%rbx, %rax, 8) # qp[7*i+v] = right_face
    
    inc %r11
    jmp .var_loop
    
.next_cell:
    # Apply density and pressure minima for cell i
    # qm and qp densities are variable 0, pressures are variable 4
    mov %r10, %rax
    imul $7, %rax
    
    # Check and fix densities in qm
    movsd (%r15, %rax, 8), %xmm0 # qm[7*i+0] = density
    movsd -8(%rbp), %xmm1        # smalldens
    comisd %xmm1, %xmm0
    jge .qm_dens_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_dens_ok:
    
    # Check and fix densities in qp
    movsd (%rbx, %rax, 8), %xmm0 # qp[7*i+0] = density
    movsd -8(%rbp), %xmm1        # smalldens
    comisd %xmm1, %xmm0
    jge .qp_dens_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_dens_ok:
    
    # Check and fix pressures in qm
    mov %rax, %rcx
    add $32, %rcx                # offset to variable 4 (4*8)
    movsd (%r15, %rcx), %xmm0    # qm[7*i+4] = pressure
    movsd -16(%rbp), %xmm1       # smallpres
    comisd %xmm1, %xmm0
    jge .qm_pres_ok
    movsd %xmm1, (%r15, %rcx)
.qm_pres_ok:
    
    # Check and fix pressures in qp
    movsd (%rbx, %rcx), %xmm0    # qp[7*i+4] = pressure
    movsd -16(%rbp), %xmm1       # smallpres
    comisd %xmm1, %xmm0
    jge .qp_pres_ok
    movsd %xmm1, (%rbx, %rcx)
.qp_pres_ok:
    
    inc %r10
    jmp .cell_loop
    
.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

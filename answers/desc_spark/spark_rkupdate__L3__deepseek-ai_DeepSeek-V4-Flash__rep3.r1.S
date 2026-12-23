    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3
    #   xmm5 = smalldens
    #   xmm6 = smalle

    push   %rbp
    mov    %rsp, %rbp

    # Compute dt/dx
    divsd  %xmm1, %xmm0          # xmm0 = dt/dx
    mulsd  %xmm4, %xmm0          # xmm0 = c3*(dt/dx)

    # Save constants in callee-saved registers (we'll need them across loop)
    # We'll keep c1, c2, factor in xmm8, xmm9, xmm10 (volatile, but we don't call functions)
    vbroadcastsd %xmm2, %ymm8    # c1 broadcast
    vbroadcastsd %xmm3, %ymm9    # c2 broadcast
    vbroadcastsd %xmm0, %ymm10   # factor = c3*dt/dx broadcast

    # Also keep scalar versions in xmm for convenience
    movsd  %xmm2, %xmm11         # c1
    movsd  %xmm3, %xmm12         # c2
    movsd  %xmm0, %xmm13         # factor

    # Save smalldens and smalle in xmm14, xmm15
    movsd  %xmm5, %xmm14
    movsd  %xmm6, %xmm15

    xor    %rax, %rax            # i = 0 (element index: 6*i double offset)
    mov    %rdi, %r10            # n
    test   %r10, %r10
    jle    .Lend

    # Main loop over cells (scalar for correctness, can be optimized later)
.Lloop:
    # Compute byte offset for this cell: 6*i * 8 = 48*i
    mov    %rax, %r11            # r11 = i (since rax = i)
    imul   $48, %r11             # byte offset for s0/s

    # Load s0[0..5] (6 doubles) into xmm0, xmm1, xmm2
    movsd  0(%rsi,%r11), %xmm0
    movsd  8(%rsi,%r11), %xmm1
    movsd  16(%rsi,%r11), %xmm2
    movsd  24(%rsi,%r11), %xmm3
    movsd  32(%rsi,%r11), %xmm4
    movsd  40(%rsi,%r11), %xmm5

    # Load s[0..5] (input values, but we will overwrite later)
    movsd  0(%rdx,%r11), %xmm6
    movsd  8(%rdx,%r11), %xmm7
    movsd  16(%rdx,%r11), %xmm8
    movsd  24(%rdx,%r11), %xmm9
    movsd  32(%rdx,%r11), %xmm10
    movsd  40(%rdx,%r11), %xmm11

    # Compute flux offsets
    # left face f = i, byte offset = 5*i*8 = 40*i
    mov    %rax, %r12
    imul   $40, %r12             # r12 = 5*i*8
    lea    (%rcx,%r12), %r13     # r13 = &flux[5*i] (left)
    lea    40(%r13), %r14        # r14 = &flux[5*(i+1)] (right)

    # For each component c=0..4 (mass, mx, my, mz, energy), compute:
    #   val = c1*s0[c] + c2*s[c] - factor*(flux[r][c] - flux[l][c])
    # Store to s[6i+c]

    # Component 0: density
    movsd  (%rsi,%r11), %xmm0
    mulsd  %xmm11, %xmm0         # c1*s0[0]
    movsd  (%rdx,%r11), %xmm1
    mulsd  %xmm12, %xmm1         # c2*s[0]
    addsd  %xmm1, %xmm0          # c1*s0 + c2*s
    movsd  (%r14), %xmm1
    subsd  (%r13), %xmm1
    mulsd  %xmm13, %xmm1
    subsd  %xmm1, %xmm0          # new mass
    maxsd  %xmm14, %xmm0         # max with smalldens
    movsd  %xmm0, (%rdx,%r11)    # store new density

    # Component 1: x-momentum -> velocity
    movsd  8(%rsi,%r11), %xmm0
    mulsd  %xmm11, %xmm0
    movsd  8(%rdx,%r11), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%r14), %xmm1
    subsd  8(%r13), %xmm1
    mulsd  %xmm13, %xmm1
    subsd  %xmm1, %xmm0          # momentum_x
    divsd  (%rdx,%r11), %xmm0    # / density
    movsd  %xmm0, 8(%rdx,%r11)   # store vx

    # Component 2: y-momentum -> velocity
    movsd  16(%rsi,%r11), %xmm0
    mulsd  %xmm11, %xmm0
    movsd  16(%rdx,%r11), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r14), %xmm1
    subsd  16(%r13), %xmm1
    mulsd  %xmm13, %xmm1
    subsd  %xmm1, %xmm0
    divsd  (%rdx,%r11), %xmm0
    movsd  %xmm0, 16(%rdx,%r11)  # store vy

    # Component 3: z-momentum -> velocity
    movsd  24(%rsi,%r11), %xmm0
    mulsd  %xmm11, %xmm0
    movsd  24(%rdx,%r11), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%r14), %xmm1
    subsd  24(%r13), %xmm1
    mulsd  %xmm13, %xmm1
    subsd  %xmm1, %xmm0
    divsd  (%rdx,%r11), %xmm0
    movsd  %xmm0, 24(%rdx,%r11)  # store vz

    # Component 4: energy -> total energy per mass
    movsd  32(%rsi,%r11), %xmm0
    mulsd  %xmm11, %xmm0
    movsd  32(%rdx,%r11), %xmm1
    mulsd  %xmm12, %xmm1
    addsd  %xmm1, %xmm0
    movsd  32(%r14), %xmm1
    subsd  32(%r13), %xmm1
    mulsd  %xmm13, %xmm1
    subsd  %xmm1, %xmm0
    divsd  (%rdx,%r11), %xmm0
    maxsd  %xmm15, %xmm0         # max with smalle
    movsd  %xmm0, 32(%rdx,%r11)  # store total energy per mass

    # Component 5: internal energy = total - 0.5*(vx^2+vy^2+vz^2), max with smalle
    movsd  32(%rdx,%r11), %xmm0  # total energy
    # vx^2
    movsd  8(%rdx,%r11), %xmm1
    mulsd  %xmm1, %xmm1
    # vy^2
    movsd  16(%rdx,%r11), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    # vz^2
    movsd  24(%rdx,%r11), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    # 0.5 * sum
    mulsd  .Lhalf(%rip), %xmm1
    subsd  %xmm1, %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 40(%rdx,%r11)  # store internal energy

    # Next cell
    inc    %rax
    dec    %r10
    jnz    .Lloop

.Lend:
    vzeroupper
    pop    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
    .size spark_rkupdate, .-spark_rkupdate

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
    sub    $64, %rsp
    # Allocate 64 bytes for local variables:
    #   0-7:   c1
    #   8-15:  c2
    #   16-23: factor
    #   24-31: smalldens
    #   32-39: smalle
    #   40-47: density (temp)
    #   48-55: totalE (temp)
    #   56-63: scratch

    # Compute factor = c3 * (dt / dx)
    divsd  %xmm1, %xmm0          # xmm0 = dt/dx
    mulsd  %xmm4, %xmm0          # xmm0 = c3*dt/dx

    # Store constants in stack
    movsd  %xmm2, -64(%rbp)      # c1
    movsd  %xmm3, -56(%rbp)      # c2
    movsd  %xmm0, -48(%rbp)      # factor
    movsd  %xmm5, -40(%rbp)      # smalldens
    movsd  %xmm6, -32(%rbp)      # smalle

    xor    %rax, %rax            # i = 0
    mov    %rdi, %r10            # n
    test   %r10, %r10
    jle    .Lend

.Lloop:
    # byte offset for cell i in s0/s: 48*i
    mov    %rax, %r11
    imul   $48, %r11

    # Compute flux pointers
    # left: flux + 5*i*8 = flux + 40*i
    mov    %rax, %r12
    imul   $40, %r12
    lea    (%rcx,%r12), %r13     # r13 = &flux[5*i]
    lea    40(%r13), %r14        # r14 = &flux[5*(i+1)]

    # ---- Component 0: mass -> new density, max with smalldens ----
    movsd  0(%rsi,%r11), %xmm0
    mulsd  -64(%rbp), %xmm0      # c1*s0[0]
    movsd  0(%rdx,%r11), %xmm1
    mulsd  -56(%rbp), %xmm1      # c2*s[0]
    addsd  %xmm1, %xmm0
    movsd  (%r14), %xmm1
    subsd  (%r13), %xmm1
    mulsd  -48(%rbp), %xmm1
    subsd  %xmm1, %xmm0          # new mass
    maxsd  -40(%rbp), %xmm0
    movsd  %xmm0, 0(%rdx,%r11)   # store density
    movsd  %xmm0, -40(%rbp)      # save density for later use

    # ---- Component 1: x-momentum -> vx ----
    movsd  8(%rsi,%r11), %xmm0
    mulsd  -64(%rbp), %xmm0
    movsd  8(%rdx,%r11), %xmm1
    mulsd  -56(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%r14), %xmm1
    subsd  8(%r13), %xmm1
    mulsd  -48(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -40(%rbp), %xmm0      # / density
    movsd  %xmm0, 8(%rdx,%r11)   # store vx

    # ---- Component 2: y-momentum -> vy ----
    movsd  16(%rsi,%r11), %xmm0
    mulsd  -64(%rbp), %xmm0
    movsd  16(%rdx,%r11), %xmm1
    mulsd  -56(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  16(%r14), %xmm1
    subsd  16(%r13), %xmm1
    mulsd  -48(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -40(%rbp), %xmm0
    movsd  %xmm0, 16(%rdx,%r11)  # store vy

    # ---- Component 3: z-momentum -> vz ----
    movsd  24(%rsi,%r11), %xmm0
    mulsd  -64(%rbp), %xmm0
    movsd  24(%rdx,%r11), %xmm1
    mulsd  -56(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%r14), %xmm1
    subsd  24(%r13), %xmm1
    mulsd  -48(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -40(%rbp), %xmm0
    movsd  %xmm0, 24(%rdx,%r11)  # store vz

    # ---- Component 4: energy -> total E per mass, max with smalle ----
    movsd  32(%rsi,%r11), %xmm0
    mulsd  -64(%rbp), %xmm0
    movsd  32(%rdx,%r11), %xmm1
    mulsd  -56(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  32(%r14), %xmm1
    subsd  32(%r13), %xmm1
    mulsd  -48(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -40(%rbp), %xmm0
    maxsd  -32(%rbp), %xmm0
    movsd  %xmm0, 32(%rdx,%r11)  # store total energy
    movsd  %xmm0, -32(%rbp)      # save totalE

    # ---- Component 5: internal energy = totalE - 0.5*(vx^2+vy^2+vz^2), max with smalle ----
    movsd  -32(%rbp), %xmm0      # totalE
    movsd  8(%rdx,%r11), %xmm1   # vx
    mulsd  %xmm1, %xmm1
    movsd  16(%rdx,%r11), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  24(%rdx,%r11), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  .Lhalf(%rip), %xmm1
    subsd  %xmm1, %xmm0
    maxsd  -32(%rbp), %xmm0
    movsd  %xmm0, 40(%rdx,%r11)

    # next cell
    inc    %rax
    dec    %r10
    jnz    .Lloop

.Lend:
    vzeroupper
    mov    %rbp, %rsp
    pop    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
    .text
    .size spark_rkupdate, .-spark_rkupdate

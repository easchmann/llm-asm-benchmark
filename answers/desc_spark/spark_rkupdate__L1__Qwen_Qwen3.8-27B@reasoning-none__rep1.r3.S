    .file   "spark_rkupdate.s"
    .text
    .globl  spark_rkupdate
    .p2align 4

    # System V x86-64 calling convention:
    # arg1: rdi = n
    # arg2: rsi = s0
    # arg3: rdx = s
    # arg4: rcx = flux
    # arg5: xmm0 = dt
    # arg6: xmm1 = dx
    # arg7: [rsp+8*6] = c1       (stack offset relative to entry rsp)
    # arg8: [rsp+8*7] = c2
    # arg9: [rsp+8*8] = c3
    # arg10:[rsp+8*9] = smalldens
    # arg11:[rsp+8*10]= smalle

    .type   spark_rkupdate, @function
spark_rkupdate:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # At this point, rsp = R - 48 where R is the stack pointer right after the call
    # Arguments on stack are at R + 8*(argnum-1) for argnum >= 7.
    # c1 at rsp + 96, c2 at rsp + 104, c3 at rsp + 112, smalldens at rsp + 120, smalle at rsp + 128

    # Load scalar arguments from stack
    movsd   96(%rsp),   %xmm0     # c1
    movsd   104(%rsp),  %xmm1     # c2
    movsd   112(%rsp),  %xmm2     # c3
    movsd   120(%rsp),  %xmm3     # smalldens
    movsd   128(%rsp),  %xmm4     # smalle

    # Compute step = -(c3 * dt) / dx
    # dt is in xmm0, dx is in xmm1
    movsd   %xmm0,        %xmm5     # xmm5 = dt
    mulsd   %xmm5,        %xmm2     # xmm2 = c3 * dt
    # Negate xmm2: step = -(c3*dt)/dx
    xorpd   %xmm6,        %xmm6     # xmm6 = 0
    subsd   %xmm2,        %xmm6     # xmm6 = -c3*dt
    # Divide by dx
    movsd   %xmm1,        %xmm7     # xmm7 = dx
    divsd   %xmm7,        %xmm6     # xmm6 = -(c3*dt)/dx = step

    # Set up loop
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux

    test    %rdi,       %rdi
    je      .Ldone

    # r12 = loop index i
    xor     %r12,       %r12      # i = 0

.Lloop:
    # r13 = s0 + i*48
    # r14 = s + i*48
    # r15 = flux + i*40
    # r8  = flux + (i+1)*40

    leaq    (%rsi,%r12,8),   %r13    # r13 = s0 + i*8
    addq    %r12,            %r13    # r13 = s0 + i*8 (we need i*48, so let me fix this)
    # Actually, let me just compute properly:
    # 6 doubles per cell = 48 bytes
    # 5 doubles per face = 40 bytes
    # Use separate multiplies or shift/add

    # Clear upper bits of r12 for 64-bit multiply
    movq    %r12,           %r14
    shlq    $3,             %r14      # r14 = i * 8
    addq    %r14,           %r14      # r14 = i * 16
    addq    %r14,           %r14      # r14 = i * 32
    addq    %r14,           %r14      # r14 = i * 64 (too much, let me use different approach)

    # Let me just use: 
    # s0_i = s0 + i*48: use lea with two shifts
    # i*48 = i*32 + i*16
    movq    %r12,           %r14
    shlq    $5,             %r14      # r14 = i*32
    movq    %r12,           %r15
    shlq    $4,             %r15      # r15 = i*16
    addq    %r14,           %r15      # r15 = i*48
    addq    %r15,           %r13      # r13 = s0 + i*48

    # s_i = s + i*48
    addq    %r15,           %r14      # r14 = i*48 (wait, r14 was i*32, let me redo)

    # Let me just do it cleanly:
    # r15 = i * 48
    # r14 = i * 40 (for flux)

    # Recompute:
    movq    %r12,           %r14
    shlq    $5,             %r14      # r14 = i*32
    movq    %r12,           %r15
    shlq    $4,             %r15      # r15 = i*16
    addq    %r14,           %r15      # r15 = i*48

    # For flux: i*40 = i*32 + i*8
    movq    %r12,           %r14
    shlq    $5,             %r14      # r14 = i*32
    movq    %r12,           %r16      # r16 not saved, let me use r11 instead
    # Actually r16 is not callee-saved, we can use it

    # Let me use r11 for temporary
    movq    %r12,           %r11
    shlq    $3,             %r11      # r11 = i*8
    addq    %r14,           %r11      # r11 = i*40

    # r13 = s0 + i*48
    leaq    0(%rsi,%r15),   %r13
    # r14 = s + i*48 (but r14 is i*32 now, let me recompute)
    # r15 = i*48
    leaq    0(%rdx,%r15),   %r14
    # r11 = flux + i*40
    leaq    0(%rcx,%r11),   %r11      # r11 = flux_i
    # r8 = flux_ip1 = flux + (i+1)*40 = flux + i*40 + 40
    addq    $40,            %r11
    movq    %r11,           %r8       # r8 = flux_ip1

    # W[0] = c1*rho0 + c2*rho + step*(flux_ip1[0] - flux_i[0])
    # Need to recompute flux_i. r11 is now flux_ip1. flux_i = r11 - 40
    subq    $40,            %r11      # r11 = flux_i again

    movsd   (%r13),        %xmm20    # rho0
    movsd   (%r14),        %xmm21    # rho
    movsd   (%r11),        %xmm22    # flux_i[0]
    movsd   (%r8),         %xmm23    # flux_ip1[0]
    subsd   %xmm22,        %xmm23    # xmm23 = flux_ip1[0] - flux_i[0]
    mulsd   %xmm6,         %xmm23    # xmm23 = step * diff0
    mulsd   %xmm0,         %xmm20    # xmm20 = c1 * rho0
    mulsd   %xmm1,         %xmm21    # xmm21 = c2 * rho
    addsd   %xmm21,        %xmm20
    addsd   %xmm23,        %xmm20
    movapd  %xmm20,        %xmm16    # W[0]

    # W[1] = c1*(rho0*vx0) + c2*(rho*vx) + step*(flux_ip1[1] - flux_i[1])
    movsd   (%r13),        %xmm20    # rho0
    movsd   8(%r13),       %xmm21    # vx0
    mulsd   %xmm21,        %xmm20    # rho0 * vx0
    movsd   (%r14),        %xmm22    # rho
    movsd   8(%r14),       %xmm23    # vx
    mulsd   %xmm23,        %xmm22    # rho * vx
    movsd   8(%r11),       %xmm24    # flux_i[1]
    movsd   8(%r8),        %xmm25    # flux_ip1[1]
    subsd   %xmm24,        %xmm25    # diff1
    mulsd   %xmm6,         %xmm25    # step * diff1
    mulsd   %xmm0,         %xmm20    # c1 * (rho0*vx0)
    mulsd   %xmm1,         %xmm22    # c2 * (rho*vx)
    addsd   %xmm22,        %xmm20
    addsd   %xmm25,        %xmm20
    movapd  %xmm20,        %xmm17    # W[1]

    # W[2] = c1*(rho0*vy0) + c2*(rho*vy) + step*(flux_ip1[2] - flux_i[2])
    movsd   (%r13),        %xmm20    # rho0
    movsd   16(%r13),      %xmm21    # vy0
    mulsd   %xmm21,        %xmm20    # rho0 * vy0
    movsd   (%r14),        %xmm22    # rho
    movsd   16(%r14),      %xmm23    # vy
    mulsd   %xmm23,        %xmm22    # rho * vy
    movsd   16(%r11),      %xmm24    # flux_i[2]
    movsd   16(%r8),       %xmm25    # flux_ip1[2]
    subsd   %xmm24,        %xmm25    # diff2
    mulsd   %xmm6,         %xmm25    # step * diff2
    mulsd   %xmm0,         %xmm20    # c1 * (rho0*vy0)
    mulsd   %xmm1,         %xmm22    # c2 * (rho*vy)
    addsd   %xmm22,        %xmm20
    addsd   %xmm25,        %xmm20
    movapd  %xmm20,        %xmm18    # W[2]

    # W[3] = c1*(rho0*vz0) + c2*(rho*vz) + step*(flux_ip1[3] - flux_i[3])
    movsd   (%r13),        %xmm20    # rho0
    movsd   24(%r13),      %xmm21    # vz0
    mulsd   %xmm21,        %xmm20    # rho0 * vz0
    movsd   (%r14),        %xmm22    # rho
    movsd   24(%r14),      %xmm23    # vz
    mulsd   %xmm23,        %xmm22    # rho * vz
    movsd   24(%r11),      %xmm24    # flux_i[3]
    movsd   24(%r8),       %xmm25    # flux_ip1[3]
    subsd   %xmm24,        %xmm25    # diff3
    mulsd   %xmm6,         %xmm25    # step * diff3
    mulsd   %xmm0,         %xmm20    # c1 * (rho0*vz0)
    mulsd   %xmm1,         %xmm22    # c2 * (rho*vz)
    addsd   %xmm22,        %xmm20
    addsd   %xmm25,        %xmm20
    movapd  %xmm20,        %xmm19    # W[3]

    # W[4] = c1*(rho0*E0) + c2*(rho*E) + step*(flux_ip1[4] - flux_i[4])
    movsd   (%r13),        %xmm20    # rho0
    movsd   32(%r13),      %xmm21    # E0
    mulsd   %xmm21,        %xmm20    # rho0 * E0
    movsd   (%r14),        %xmm22    # rho
    movsd   32(%r14),      %xmm23    # E
    mulsd   %xmm23,        %xmm22    # rho * E
    movsd   32(%r11),      %xmm24    # flux_i[4]
    movsd   32(%r8),       %xmm25    # flux_ip1[4]
    subsd   %xmm24,        %xmm25    # diff4
    mulsd   %xmm6,         %xmm25    # step * diff4
    mulsd   %xmm0,         %xmm20    # c1 * (rho0*E0)
    mulsd   %xmm1,         %xmm22    # c2 * (rho*E)
    addsd   %xmm22,        %xmm20
    addsd   %xmm25,        %xmm20
    # W[4] is in xmm20

    # Now:
    # xmm16 = W[0]
    # xmm17 = W[1]
    # xmm18 = W[2]
    # xmm19 = W[3]
    # xmm20 = W[4]

    # rho' = max(W[0], smalldens)
    movapd  %xmm16,        %xmm21
    maxsd   %xmm3,         %xmm21    # xmm21 = rho'

    # vx' = W[1] / rho'
    divsd   %xmm21,        %xmm17    # xmm17 = vx'

    # vy' = W[2] / rho'
    divsd   %xmm21,        %xmm18    # xmm18 = vy'

    # vz' = W[3] / rho'
    divsd   %xmm21,        %xmm19    # xmm19 = vz'

    # E' = max(W[4] / rho', smalle)
    divsd   %xmm21,        %xmm20    # xmm20 = W[4] / rho'
    maxsd   %xmm4,         %xmm20    # xmm20 = E'
    # Save E' in xmm25
    movapd  %xmm20,        %xmm25    # xmm25 = E'

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    # Compute 0.5*(vx'^2 + vy'^2 + vz'^2)
    movapd  %xmm17,        %xmm22    # vx'
    mulsd   %xmm17,        %xmm22    # vx'^2
    movapd  %xmm18,        %xmm23    # vy'
    mulsd   %xmm18,        %xmm23    # vy'^2
    addsd   %xmm23,        %xmm22    # vx'^2 + vy'^2
    movapd  %xmm19,        %xmm24    # vz'
    mulsd   %xmm19,        %xmm24    # vz'^2
    addsd   %xmm24,        %xmm22    # vx'^2 + vy'^2 + vz'^2

    # Multiply by 0.5
    xorpd   %xmm26,        %xmm26
    movq    $0x3FE0000000000000, %xmm26  # xmm26 = 0.5
    mulsd   %xmm26,        %xmm22    # xmm22 = 0.5 * (vx'^2 + vy'^2 + vz'^2)

    # e' = E' - 0.5*(...)
    subsd   %xmm22,        %xmm25    # xmm25 = E' - 0.5*(...)

    # e' = max(xmm25, smalle)
    maxsd   %xmm4,         %xmm25    # xmm25 = e'

    # Store results to s[i]:
    # s[i] <- (rho', vx', vy', vz', E', e')
    # rho' in xmm21, vx' in xmm17, vy' in xmm18, vz' in xmm19, E' in xmm20, e' in xmm25
    movsd   %xmm21,        (%r14)
    movsd   %xmm17,        8(%r14)
    movsd   %xmm18,        16(%r14)
    movsd   %xmm19,        24(%r14)
    movsd   %xmm20,        32(%r14)
    movsd   %xmm25,        40(%r14)

    # Increment i
    addq    $1,            %r12
    cmpq    %rdi,          %r12
    jl      .Lloop

.Ldone:
    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_rkupdate, .-spark_rkupdate

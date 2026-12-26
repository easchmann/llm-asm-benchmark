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
    # Compute i*48 and i*40
    # i*48 = i*32 + i*16
    movq    %r12,           %r14      # r14 = i
    shlq    $5,             %r14      # r14 = i*32
    movq    %r12,           %r15      # r15 = i
    shlq    $4,             %r15      # r15 = i*16
    addq    %r14,           %r15      # r15 = i*48

    # i*40 = i*32 + i*8
    movq    %r12,           %r11      # r11 = i
    shlq    $3,             %r11      # r11 = i*8
    movq    %r12,           %r14      # r14 = i (reuse, we'll recompute i*32)
    shlq    $5,             %r14      # r14 = i*32
    addq    %r11,           %r14      # r14 = i*40

    # r13 = s0 + i*48
    leaq    0(%rsi,%r15),   %r13
    # r14 = s + i*48
    leaq    0(%rdx,%r15),   %r14
    # r11 = flux + i*40
    leaq    0(%rcx,%r14),   %r11      # r11 = flux_i
    # r8 = flux + (i+1)*40 = flux + i*40 + 40
    addq    $40,            %r11
    movq    %r11,           %r8       # r8 = flux_ip1
    subq    $40,            %r11      # r11 = flux_i again

    # W[0] = c1*rho0 + c2*rho + step*(flux_ip1[0] - flux_i[0])
    movsd   (%r13),        %xmm10    # rho0
    movsd   (%r14),        %xmm11    # rho
    movsd   (%r11),        %xmm12    # flux_i[0]
    movsd   (%r8),         %xmm13    # flux_ip1[0]
    subsd   %xmm12,        %xmm13    # xmm13 = flux_ip1[0] - flux_i[0]
    mulsd   %xmm6,         %xmm13    # xmm13 = step * diff0
    mulsd   %xmm0,         %xmm10    # xmm10 = c1 * rho0
    mulsd   %xmm1,         %xmm11    # xmm11 = c2 * rho
    addsd   %xmm11,        %xmm10
    addsd   %xmm13,        %xmm10
    movapd  %xmm10,        %xmm16    # W[0]

    # W[1] = c1*(rho0*vx0) + c2*(rho*vx) + step*(flux_ip1[1] - flux_i[1])
    movsd   (%r13),        %xmm10    # rho0
    movsd   8(%r13),       %xmm11    # vx0
    mulsd   %xmm11,        %xmm10    # rho0 * vx0
    movsd   (%r14),        %xmm12    # rho
    movsd   8(%r14),       %xmm13    # vx
    mulsd   %xmm13,        %xmm12    # rho * vx
    movsd   8(%r11),       %xmm14    # flux_i[1]
    movsd   8(%r8),        %xmm15    # flux_ip1[1]
    subsd   %xmm14,        %xmm15    # diff1
    mulsd   %xmm6,         %xmm15    # step * diff1
    mulsd   %xmm0,         %xmm10    # c1 * (rho0*vx0)
    mulsd   %xmm1,         %xmm12    # c2 * (rho*vx)
    addsd   %xmm12,        %xmm10
    addsd   %xmm15,        %xmm10
    movapd  %xmm10,        %xmm17    # W[1]

    # W[2] = c1*(rho0*vy0) + c2*(rho*vy) + step*(flux_ip1[2] - flux_i[2])
    movsd   (%r13),        %xmm10    # rho0
    movsd   16(%r13),      %xmm11    # vy0
    mulsd   %xmm11,        %xmm10    # rho0 * vy0
    movsd   (%r14),        %xmm12    # rho
    movsd   16(%r14),      %xmm13    # vy
    mulsd   %xmm13,        %xmm12    # rho * vy
    movsd   16(%r11),      %xmm14    # flux_i[2]
    movsd   16(%r8),       %xmm15    # flux_ip1[2]
    subsd   %xmm14,        %xmm15    # diff2
    mulsd   %xmm6,         %xmm15    # step * diff2
    mulsd   %xmm0,         %xmm10    # c1 * (rho0*vy0)
    mulsd   %xmm1,         %xmm12    # c2 * (rho*vy)
    addsd   %xmm12,        %xmm10
    addsd   %xmm15,        %xmm10
    movapd  %xmm10,        %xmm18    # W[2]

    # W[3] = c1*(rho0*vz0) + c2*(rho*vz) + step*(flux_ip1[3] - flux_i[3])
    movsd   (%r13),        %xmm10    # rho0
    movsd   24(%r13),      %xmm11    # vz0
    mulsd   %xmm11,        %xmm10    # rho0 * vz0
    movsd   (%r14),        %xmm12    # rho
    movsd   24(%r14),      %xmm13    # vz
    mulsd   %xmm13,        %xmm12    # rho * vz
    movsd   24(%r11),      %xmm14    # flux_i[3]
    movsd   24(%r8),       %xmm15    # flux_ip1[3]
    subsd   %xmm14,        %xmm15    # diff3
    mulsd   %xmm6,         %xmm15    # step * diff3
    mulsd   %xmm0,         %xmm10    # c1 * (rho0*vz0)
    mulsd   %xmm1,         %xmm12    # c2 * (rho*vz)
    addsd   %xmm12,        %xmm10
    addsd   %xmm15,        %xmm10
    movapd  %xmm10,        %xmm19    # W[3]

    # W[4] = c1*(rho0*E0) + c2*(rho*E) + step*(flux_ip1[4] - flux_i[4])
    movsd   (%r13),        %xmm10    # rho0
    movsd   32(%r13),      %xmm11    # E0
    mulsd   %xmm11,        %xmm10    # rho0 * E0
    movsd   (%r14),        %xmm12    # rho
    movsd   32(%r14),      %xmm13    # E
    mulsd   %xmm13,        %xmm12    # rho * E
    movsd   32(%r11),      %xmm14    # flux_i[4]
    movsd   32(%r8),       %xmm15    # flux_ip1[4]
    subsd   %xmm14,        %xmm15    # diff4
    mulsd   %xmm6,         %xmm15    # step * diff4
    mulsd   %xmm0,         %xmm10    # c1 * (rho0*E0)
    mulsd   %xmm1,         %xmm12    # c2 * (rho*E)
    addsd   %xmm12,        %xmm10
    addsd   %xmm15,        %xmm10
    # W[4] is in xmm10

    # Now:
    # xmm16 = W[0]
    # xmm17 = W[1]
    # xmm18 = W[2]
    # xmm19 = W[3]
    # xmm10 = W[4]

    # rho' = max(W[0], smalldens)
    movapd  %xmm16,        %xmm20
    maxsd   %xmm3,         %xmm20    # xmm20 = rho'

    # vx' = W[1] / rho'
    movapd  %xmm17,        %xmm21
    divsd   %xmm20,        %xmm21    # xmm21 = vx'

    # vy' = W[2] / rho'
    movapd  %xmm18,        %xmm22
    divsd   %xmm20,        %xmm22    # xmm22 = vy'

    # vz' = W[3] / rho'
    movapd  %xmm19,        %xmm23
    divsd   %xmm20,        %xmm23    # xmm23 = vz'

    # E' = max(W[4] / rho', smalle)
    movapd  %xmm10,        %xmm24
    divsd   %xmm20,        %xmm24    # xmm24 = W[4] / rho'
    maxsd   %xmm4,         %xmm24    # xmm24 = E'

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    # Compute 0.5*(vx'^2 + vy'^2 + vz'^2)
    movapd  %xmm21,        %xmm25    # vx'
    mulsd   %xmm21,        %xmm25    # vx'^2
    movapd  %xmm22,        %xmm26    # vy'
    mulsd   %xmm22,        %xmm26    # vy'^2
    addsd   %xmm26,        %xmm25    # vx'^2 + vy'^2
    movapd  %xmm23,        %xmm27    # vz'
    mulsd   %xmm23,        %xmm27    # vz'^2
    addsd   %xmm27,        %xmm25    # vx'^2 + vy'^2 + vz'^2

    # Multiply by 0.5
    xorpd   %xmm28,        %xmm28
    movq    $0x3FE0000000000000, %xmm28  # xmm28 = 0.5
    mulsd   %xmm28,        %xmm25    # xmm25 = 0.5 * (vx'^2 + vy'^2 + vz'^2)

    # e' = E' - 0.5*(...)
    subsd   %xmm25,        %xmm24    # xmm24 = E' - 0.5*(...)

    # e' = max(xmm24, smalle)
    maxsd   %xmm4,         %xmm24    # xmm24 = e'

    # Store results to s[i]:
    # s[i] <- (rho', vx', vy', vz', E', e')
    # rho' in xmm20, vx' in xmm21, vy' in xmm22, vz' in xmm23, E' in xmm24 (but we overwrote it with e')
    # Wait, we need E' separately. Let me save E' before computing e'
    # Actually, let me redo: save E' in xmm29
    # Recompute: E' was in xmm24 before we subtracted. Let me save it properly.

    # Let me redo the last part more carefully:
    # We have:
    # rho' = xmm20
    # vx' = xmm21
    # vy' = xmm22
    # vz' = xmm23
    # We need E' and e'

    # E' = max(W[4]/rho', smalle) -- we already have this
    # Let me restructure:

    # Actually, let me just recompute cleanly:
    # Store rho'
    movsd   %xmm20,        (%r14)
    # Store vx'
    movsd   %xmm21,        8(%r14)
    # Store vy'
    movsd   %xmm22,        16(%r14)
    # Store vz'
    movsd   %xmm23,        24(%r14)

    # Now compute E' and e'
    # E' = max(W[4]/rho', smalle)
    # W[4] is in xmm10, rho' in xmm20
    movapd  %xmm10,        %xmm25
    divsd   %xmm20,        %xmm25    # xmm25 = W[4]/rho'
    maxsd   %xmm4,         %xmm25    # xmm25 = E'
    movsd   %xmm25,        32(%r14)  # store E'

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    # Compute 0.5*(vx'^2 + vy'^2 + vz'^2)
    movapd  %xmm21,        %xmm26    # vx'
    mulsd   %xmm21,        %xmm26    # vx'^2
    movapd  %xmm22,        %xmm27    # vy'
    mulsd   %xmm22,        %xmm27    # vy'^2
    addsd   %xmm27,        %xmm26    # vx'^2 + vy'^2
    movapd  %xmm23,        %xmm28    # vz'
    mulsd   %xmm23,        %xmm28    # vz'^2
    addsd   %xmm28,        %xmm26    # vx'^2 + vy'^2 + vz'^2

    # Multiply by 0.5
    xorpd   %xmm29,        %xmm29
    movq    $0x3FE0000000000000, %xmm29  # xmm29 = 0.5
    mulsd   %xmm29,        %xmm26    # xmm26 = 0.5 * (vx'^2 + vy'^2 + vz'^2)

    # e' = E' - 0.5*(...)
    subsd   %xmm26,        %xmm25    # xmm25 = E' - 0.5*(...)

    # e' = max(xmm25, smalle)
    maxsd   %xmm4,         %xmm25    # xmm25 = e'
    movsd   %xmm25,        40(%r14)  # store e'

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

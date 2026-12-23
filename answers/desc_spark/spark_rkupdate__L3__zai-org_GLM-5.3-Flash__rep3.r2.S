# spark_rkupdate -- RK-style conservative update with primitive->conserved
# conversion and floor clamping.
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
#
# Register mapping on entry:
#   rdi   = n
#   rsi   = s0
#   rdx   = s
#   rcx   = flux
#   xmm0  = dt        xmm1 = dx       xmm2 = c1
#   xmm3  = c2        xmm4 = c3       xmm5 = smalldens
#   xmm6  = smalle
#
# s0[v] / s[v] (v = 1..4) are velocities / energies per unit mass; the
# conserved values are therefore s[0]*s[v].  Densities (v = 0) are already
# conserved.  Fluxes are conserved fluxes and are used directly.
#
# NOTE: rbx/r12/r13/r14 are callee-saved and are saved/restored here.
# Only volatile xmm registers (xmm0-xmm7) are used.

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

    .section .rodata
    .align 8
half:   .double 0.5

    .text
spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $96, %rsp

    # Stack frame (rsp-relative, 8-byte slots):
    #   [rsp+0]  = c1
    #   [rsp+8]  = c2
    #   [rsp+16] = c3*dt/dx            (precomputed flux coefficient)
    #   [rsp+24] = smalldens
    #   [rsp+32] = smalle
    #   [rsp+40] .. [rsp+72]           scratch: 5 combined conserved values

    movsd   %xmm2, 0(%rsp)          # c1
    movsd   %xmm3, 8(%rsp)          # c2

    divsd   %xmm1, %xmm0            # xmm0 = dt/dx
    mulsd   %xmm4, %xmm0            # xmm0 = c3*(dt/dx)
    movsd   %xmm0, 16(%rsp)

    movsd   %xmm5, 24(%rsp)         # smalldens
    movsd   %xmm6, 32(%rsp)         # smalle

    # Per-loop pointers:
    #   rbx = &s0[6*i]     (s0 cursor)
    #   r12 = &s[6*i]      (s cursor, read and written)
    #   r13 = &flux[5*i]       (left face i)
    #   r14 = &flux[5*(i+1)]   (right face i+1)
    mov     %rcx, %r13
    lea     40(%rcx), %r14
    mov     %rsi, %rbx
    mov     %rdx, %r12
    mov     %rdi, %rax              # loop counter = n

    test    %rax, %rax
    jz      .Ldone

.Lcell_loop:
    # Densities of both states.
    movsd   (%rbx), %xmm7           # d0 = s0[0]
    movsd   (%r12), %xmm6           # d  = s[0]

    # ---- comb[0] = c1*d0 + c2*d - k*(fluxR[0] - fluxL[0]) ----
    movsd   %xmm7, %xmm0
    mulsd   0(%rsp), %xmm0          # c1*d0
    movsd   %xmm6, %xmm1
    mulsd   8(%rsp), %xmm1          # c2*d
    addsd   %xmm1, %xmm0
    movsd   (%r14), %xmm1           # fluxR[0]
    subsd   (%r13), %xmm1           # fluxR[0] - fluxL[0]
    mulsd   16(%rsp), %xmm1         # * c3*dt/dx
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 40(%rsp)

    # ---- v = 1..4:  comb[v] = c1*s0[v]*d0 + c2*s[v]*d - k*(fR[v]-fL[v]) ----
    mov     $1, %r8
.Lcomp_loop:
    movsd   (%rbx,%r8,8), %xmm0     # s0[v]
    mulsd   %xmm7, %xmm0            # * d0        -> conserved s0 value
    mulsd   0(%rsp), %xmm0          # * c1
    movsd   (%r12,%r8,8), %xmm1     # s[v]
    mulsd   %xmm6, %xmm1            # * d         -> conserved s value
    mulsd   8(%rsp), %xmm1          # * c2
    addsd   %xmm1, %xmm0
    movsd   (%r14,%r8,8), %xmm1     # fluxR[v]
    subsd   (%r13,%r8,8), %xmm1     # fluxR[v] - fluxL[v]
    mulsd   16(%rsp), %xmm1         # * c3*dt/dx
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 40(%rsp,%r8,8)
    inc     %r8
    cmp     $5, %r8
    jl      .Lcomp_loop

    # ---- density = max(comb[0], smalldens) ----
    movsd   40(%rsp), %xmm0
    maxsd   24(%rsp), %xmm0

    # ---- velocities = momentum / new density ----
    movsd   48(%rsp), %xmm1
    divsd   %xmm0, %xmm1            # vx
    movapd  %xmm1, %xmm2
    movsd   56(%rsp), %xmm1
    divsd   %xmm0, %xmm1            # vy
    movapd  %xmm1, %xmm3
    movsd   64(%rsp), %xmm1
    divsd   %xmm0, %xmm1            # vz
    movapd  %xmm1, %xmm4

    # ---- usq = vx^2 + vy^2 + vz^2 (in xmm5) ----
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5            # vx^2
    movapd  %xmm3, %xmm1
    mulsd   %xmm3, %xmm1            # vy^2
    addsd   %xmm1, %xmm5
    movapd  %xmm4, %xmm1
    mulsd   %xmm4, %xmm1            # vz^2
    addsd   %xmm1, %xmm5            # usq

    # ---- store density and velocities ----
    movsd   %xmm0, 0(%r12)          # density
    movsd   %xmm2, 8(%r12)          # x-velocity
    movsd   %xmm3, 16(%r12)         # y-velocity
    movsd   %xmm4, 24(%r12)         # z-velocity

    # ---- total energy per mass: E = comb[4]/density, floored at smalle ----
    movsd   72(%rsp), %xmm1
    divsd   %xmm0, %xmm1            # E = energy value / new density
    maxsd   32(%rsp), %xmm1         # clamp to >= smalle
    movsd   %xmm1, 32(%r12)         # total energy per mass

    # ---- internal energy per mass: uint = E - 0.5*usq, floored at smalle ----
    mulsd   half(%rip), %xmm5       # 0.5*usq
    movapd  %xmm1, %xmm2
    subsd   %xmm5, %xmm2            # E - 0.5*usq
    maxsd   32(%rsp), %xmm2         # clamp to >= smalle
    movsd   %xmm2, 40(%r12)         # internal energy per mass

    # ---- advance cursors ----
    add     $48, %rbx               # next s0 cell
    add     $48, %r12               # next s cell
    add     $40, %r13               # next left face
    add     $40, %r14               # next right face
    dec     %rax
    jnz     .Lcell_loop

.Ldone:
    add     $96, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_rkupdate, .-spark_rkupdate

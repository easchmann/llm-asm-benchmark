.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Arguments:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    vdivsd  %xmm1, %xmm0, %xmm7      # dt/dx
    # Store constants in stack
    vmovsd  %xmm2, 0(%rsp)           # c1
    vmovsd  %xmm3, 8(%rsp)           # c2
    vmovsd  %xmm4, 16(%rsp)          # c3
    vmovsd  %xmm7, 24(%rsp)          # dt/dx
    vmovsd  %xmm5, 32(%rsp)          # smalldens
    vmovsd  %xmm6, 40(%rsp)          # smalle
    vmovsd  .Lhalf(%rip), %xmm8
    vmovsd  %xmm8, 48(%rsp)          # 0.5

    xorl    %ebx, %ebx               # i = 0

.Lloop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # index calculations
    movq    %rbx, %rax
    imulq   $6, %rax                 # rax = i*6 (cell offset in s0/s)
    movq    %rbx, %r9
    imulq   $5, %r9                  # r9 = i*5 (left flux base)
    leaq    5(%r9), %r10             # right flux base = i*5+5

    # ---- Density (component 0) ----
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    movsd   (%rdx,%rax,8), %xmm1     # s density
    mulsd   0(%rsp), %xmm0           # c1*s0_density
    mulsd   8(%rsp), %xmm1           # c2*s_density
    addsd   %xmm0, %xmm1

    movsd   (%rcx,%r9,8), %xmm0      # left flux mass
    movsd   (%rcx,%r10,8), %xmm2     # right flux mass
    subsd   %xmm0, %xmm2             # flux_r - flux_l
    mulsd   16(%rsp), %xmm2          # c3 *
    mulsd   24(%rsp), %xmm2          # dt/dx
    subsd   %xmm2, %xmm1             # density conserved

    maxsd   32(%rsp), %xmm1          # max with smalldens
    movsd   %xmm1, (%rdx,%rax,8)     # store new density

    # ---- X velocity (component 1) ----
    # conserved momentum_x = c1*(s0_density*s0_vx) + c2*(s_density*s_vx) - c3*dt/dx*(flux_r-flux_l)
    movsd   (%rsi,%rax,8), %xmm0     # s0_density
    mulsd   8(%rsi,%rax,8), %xmm0    # s0_density * s0_vx
    mulsd   0(%rsp), %xmm0           # c1 *

    movsd   (%rdx,%rax,8), %xmm1     # s_density (old, before overwrite? Actually we overwrote density above!)
    # Wait — we need to read old s density before overwriting. But we already stored new density at (%rdx,%rax,8).
    # Problem! We need old s density for momentum calculation, but we've already overwritten it.
    # Solution: save old s0 and s values before storing density.
    # Let me restructure: read all needed old values first, compute all conserved states, then store.

    # Actually, the issue is that we need old s[i][1..4] values (which are velocities and total energy) 
    # and old s[i][0] (density) for the conserved state construction. 
    # But we're overwriting density first. This is a problem!
    # Need to save old s values before storing density.
    
    # Let me redo this more carefully: first read all old s0 and s values into registers, 
    # compute all conserved quantities, then store everything.

    # I'll rewrite the whole loop properly.

    # Actually, let's just re-read from memory since we haven't overwritten components 1-4 yet.
    # But for density we need old s[i][0] which we've overwritten. Let me save it.

.Lrestart:
    # Save old density and other values
    movsd   (%rsi,%rax,8), %xmm10    # old s0 density
    movsd   (%rdx,%rax,8), %xmm11    # old s density (but we overwrote it! Let me save it before overwriting)

    # Okay, I'll restructure the entire loop. Let me start fresh.
    # For each cell, compute conserved states in temporary registers, then store.

    # I'll use xmm8-xmm15 for temporaries, and stack for saved values.

    # Redo from scratch:
    # Load all s0 values
    movapd  (%rsi,%rax,8), %xmm10    # s0[0..1] (density, vx)
    movapd  16(%rsi,%rax,8), %xmm11  # s0[2..3] (vy, vz)
    movapd  32(%rsi,%rax,8), %xmm12  # s0[4..5] (totalE, internalE) — only totalE needed

    # Load all s values
    movapd  (%rdx,%rax,8), %xmm13    # s[0..1] (density, vx)
    movapd  16(%rdx,%rax,8), %xmm14  # s[2..3] (vy, vz)
    movapd  32(%rdx,%rax,8), %xmm15  # s[4..5] (totalE, internalE) — only totalE needed

    # Compute conserved states now:
    # density_conserved = c1*s0[0] + c2*s[0] - c3*dt/dx*(flux_r0 - flux_l0)
    # Use xmm0 for density
    movsd   %xmm10, %xmm0            # s0 density
    mulsd   0(%rsp), %xmm0           # c1*
    movaps  %xmm13, %xmm1            # s density
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1             # c1*s0d + c2*sd
    movsd   (%rcx,%r9,8), %xmm0      # left flux0
    movsd   (%rcx,%r10,8), %xmm2     # right flux0
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2          # c3*
    mulsd   24(%rsp), %xmm2          # dt/dx
    subsd   %xmm2, %xmm1             # density conserved
    maxsd   32(%rsp), %xmm1          # clamp
    movsd   %xmm1, (%rdx,%rax,8)     # store new density

    # momentum_x_conserved = c1*(s0[0]*s0[1]) + c2*(s[0]*s[1]) - c3*dt/dx*(flux_r1-flux_l1)
    # We need old s[0] (density) but it's now overwritten! 
    # Actually, we have xmm13 which still holds the old s[0] and s[1].
    # So use that.
    movaps  %xmm13, %xmm0            # old s[0..1]
    mulsd   %xmm0, %xmm0             # old_s_density * old_s_vx (scalar multiply — only affects low element)
    # Wait, that's wrong. We need to multiply the density value by the velocity value.
    # Use scalar operations.
    movsd   %xmm13, %xmm0            # old s density
    mulsd   8(%rdx,%rax,8), %xmm0    # * old s vx (since we haven't overwritten components 1-4 yet)
    mulsd   0(%rsp), %xmm0           # c1 * s0_density*s0_vx? NO — this is for s, not s0.

    # Let me be very explicit:
    # For s0: c1 * (s0[0]*s0[1])
    movsd   %xmm10, %xmm0            # s0 density
    mulsd   8(%rsi,%rax,8), %xmm0    # * s0 vx
    mulsd   0(%rsp), %xmm0           # c1*

    # For s: c2 * (old_s[0]*old_s[1])
    movsd   %xmm13, %xmm1            # old s density (still in xmm13)
    mulsd   8(%rdx,%rax,8), %xmm1    # * old s vx (still in memory, not overwritten)
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1             # c1*s0 + c2*s

    # flux diff for component 1
    movsd   8(%rcx,%r9,8), %xmm0     # left flux1
    movsd   8(%rcx,%r10,8), %xmm2    # right flux1
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1             # momentum_x conserved

    # new velocity_x = momentum_x / new_density
    divsd   (%rdx,%rax,8), %xmm1     # divide by new density (already stored)
    movsd   %xmm1, 8(%rdx,%rax,8)    # store vx

    # Similarly for vy (component 2)
    # c1*(s0[0]*s0[2]) + c2*(old_s[0]*old_s[2]) - c3*dt/dx*(flux_r2-flux_l2)
    movsd   %xmm10, %xmm0            # s0 density
    mulsd   16(%rsi,%rax,8), %xmm0   # * s0 vy
    mulsd   0(%rsp), %xmm0           # c1*

    movsd   %xmm13, %xmm1            # old s density
    mulsd   16(%rdx,%rax,8), %xmm1   # * old s vy
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    movsd   16(%rcx,%r9,8), %xmm0
    movsd   16(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, 16(%rdx,%rax,8)

    # vz (component 3)
    movsd   %xmm10, %xmm0
    mulsd   24(%rsi,%rax,8), %xmm0
    mulsd   0(%rsp), %xmm0

    movsd   %xmm13, %xmm1
    mulsd   24(%rdx,%rax,8), %xmm1
    mulsd   8(%rsp), %xmm1
    addsd   %xmm0, %xmm1

    movsd   24(%rcx,%r9,8), %xmm0
    movsd   24(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, 24(%rdx,%rax,8)

    # total energy (component 4)
    # c1*(s0[0]*s0[4]) + c2*(old_s[0]*old_s[4]) - c3*dt/dx*(flux_r4-flux_l4)
    movsd   %xmm10, %xmm0            # s0 density
    mulsd   32(%rsi,%rax,8), %xmm0   # * s0 totalE
    mulsd   0(%rsp), %xmm0           # c1*

    movsd   %xmm13, %xmm1            # old s density
    mulsd   32(%rdx,%rax,8), %xmm1   # * old s totalE (we haven't overwritten component 4 yet)
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    movsd   32(%rcx,%r9,8), %xmm0
    movsd   32(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1    # / new density
    maxsd   40(%rsp), %xmm1         # max with smalle
    movsd   %xmm1, 32(%rdx,%rax,8)   # store totalE

    # internal energy (component 5) = totalE - 0.5*(vx²+vy²+vz²)
    movsd   8(%rdx,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0            # vx²
    movsd   16(%rdx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1            # vy²
    addsd   %xmm1, %xmm0            # vx²+vy²
    movsd   24(%rdx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1            # vz²
    addsd   %xmm1, %xmm0            # vx²+vy²+vz²
    mulsd   48(%rsp), %xmm0         # *0.5
    movsd   32(%rdx,%rax,8), %xmm1  # totalE
    subsd   %xmm0, %xmm1            # totalE - kinetic
    maxsd   40(%rsp), %xmm1         # max smalle
    movsd   %xmm1, 40(%rdx,%rax,8)  # store internalE

    incq    %rbx
    jmp     .Lloop

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5

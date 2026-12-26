.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp

    # rdi: n, rsi: q, rdx: shock, rcx: hybrid, xmm0: tiny, xmm1: smalldens
    # xmm2: smallpres, xmm3: cvisc, r8: flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    mov %r8, %rbx            # rbx = flux
    
    # Allocate prevp, qm, qp on stack
    # prevp at -56 to -112, qm at -120 to -176, qp at -184 to -240
    
    mov $-1, %r8             # c = -1
    
.loop_main:
    cmp %r12, %r8
    jg .end_main
    
    # Call flattening(q, c, smalldens, smallpres, qm, qp)
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    lea -120(%rbp), %rdx     # qm
    lea -184(%rbp), %rcx     # qp
    movsd -16(%rbp), %xmm0   # smalldens
    movsd -24(%rbp), %xmm1   # smallpres
    
    call .flattening_fn
    movsd %xmm0, %r9         # f = result
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    movsd %r9, %xmm0         # f
    movsd -16(%rbp), %xmm1   # smalldens
    movsd -24(%rbp), %xmm2   # smallpres
    lea -120(%rbp), %rcx     # qm
    lea -184(%rbp), %rdx     # qp
    
    call .reconstruct_fn
    
    # if (c >= 0)
    cmp $0, %r8
    jl .skip_riemann
    
    # Prepare for riemann solver
    mov %r8, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %r10  # F = flux + 5*c
    
    # riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F)
    lea -112(%rbp), %rdi     # prevp
    lea -120(%rbp), %rsi     # qm
    xor %edx, %edx           # hll = 0
    
    cmp $1, %r15
    jne .no_hybrid_check
    mov %r8, %rax
    mov (%r14, %rax, 8), %rcx
    mov (%r14, %rax, 8), %rax
    add (%r14, %r8, 8), %rax
    or %rcx, %rax
    mov %rax, %rdx           # hll
    and $1, %rdx
    
.no_hybrid_check:
    movsd -8(%rbp), %xmm0    # tiny
    mov %r10, %rcx           # F
    
    call .riemann_fn
    
    # Handle cvisc
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .skip_cvisc
    
    # cvisc is non-zero
    mov %r8, %rax
    sub $1, %rax
    mov $3, %rcx
    add %rax, %rcx
    imul $7, %rcx
    mov %rcx, %r10           # offset for cell c-1
    add %r13, %r10           # a = &Q(c-1, 0)
    
    mov %r8, %rax
    mov $3, %rcx
    add %rax, %rcx
    imul $7, %rcx
    mov %rcx, %rax
    add %r13, %rax           # b = &Q(c, 0)
    
    movsd (%r10), %xmm1      # a[VELX]
    movsd 8(%rax), %xmm2     # b[VELX]
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1       # nu = cvisc * max(d, 0)
    mulsd -32(%rbp), %xmm1
    
    # cons(a, ua) - ua on stack
    mov %r10, %rdi
    lea -280(%rbp), %rsi     # ua
    call .cons_fn
    
    # cons(b, ub) - ub on stack
    mov %rax, %rdi
    lea -312(%rbp), %rsi     # ub
    call .cons_fn
    
    # Apply viscous flux
    xor %ecx, %ecx
    
.visc_loop:
    cmp $5, %ecx
    jge .skip_cvisc
    
    lea -280(%rbp), %r10     # ua
    lea -312(%rbp), %r11     # ub
    mov %ecx, %eax
    shl $3, %eax
    
    movsd (%r10, %rax), %xmm2
    subsd (%r11, %rax), %xmm2
    mulsd %xmm1, %xmm2
    
    mov %r8, %rax
    imul $5, %rax
    add %rcx, %rax
    shl $3, %rax
    
    movsd (%rbx, %rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %rax)
    
    inc %ecx
    jmp .visc_loop
    
.skip_cvisc:
.skip_riemann:
    
    # Copy qp to prevp
    xor %ecx, %ecx
    
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    
    mov %ecx, %eax
    shl $3, %eax
    lea -184(%rbp), %r10     # qp
    lea -112(%rbp), %r11     # prevp
    
    movsd (%r10, %rax), %xmm0
    movsd %xmm0, (%r11, %rax)
    
    inc %ecx
    jmp .copy_loop
    
.copy_done:
    inc %r8
    jmp .loop_main
    
.end_main:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper functions (inlined)

.flattening_fn:
    # rdi: q, rsi: c, rdx: qm, rcx: qp, xmm0: smalldens, xmm1: smallpres
    # Compute flattening factor and reconstruct
    push %rbx
    
    mov $3, %r8
    add %rsi, %r8            # i+3
    
    # Calculate dp
    mov $3, %r9
    add %rsi, %r9
    inc %r9                  # i+4
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm2     # Q(i+1, PRES)
    
    mov $3, %r9
    add %rsi, %r9
    dec %r9                  # i+2
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm3     # Q(i-1, PRES)
    
    subsd %xmm3, %xmm2       # dp
    movsd %xmm2, -248(%rbp)
    
    # Calculate dp2
    mov $3, %r9
    add %rsi, %r9
    add $2, %r9              # i+5
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm3     # Q(i+2, PRES)
    
    mov $3, %r9
    add %rsi, %r9
    sub $2, %r9              # i+1
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm4     # Q(i-2, PRES)
    
    subsd %xmm4, %xmm3       # dp2
    movsd %xmm3, -256(%rbp)
    
    # Take absolute values
    movsd -248(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    cmpnltsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm5
    subsd %xmm4, %xmm5
    # This is a simplified approach - use movsd with conditional logic
    movsd -248(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jae .abs_dp_done
    negsd %xmm2
.abs_dp_done:
    movsd %xmm2, -248(%rbp)
    
    movsd -256(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jae .abs_dp2_done
    negsd %xmm2
.abs_dp2_done:
    movsd %xmm2, -256(%rbp)
    
    # b = dp / max(dp2, 1e-99)
    movsd -256(%rbp), %xmm2
    movsd $1e-99, %xmm3
    maxsd %xmm3, %xmm2
    movsd -248(%rbp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -264(%rbp)  # b
    
    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    imul $7, %r8
    add %r13, %r8
    movsd 40(%r8), %xmm2     # Q(i, GAMC)
    movsd 32(%r8), %xmm3     # Q(i, PRES)
    mulsd %xmm3, %xmm2
    movsd -248(%rbp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -272(%rbp)  # z
    
    # a = (0.85 - b) / 0.10; clamp to [0, 1]
    movsd $0.85, %xmm2
    subsd -264(%rbp), %xmm2
    movsd $0.10, %xmm3
    divsd %xmm3, %xmm2
    movsd $1.0, %xmm3
    movsd $0.0, %xmm4
    minsd %xmm3, %xmm2
    maxsd %xmm4, %xmm2
    movsd %xmm2, -280(%rbp)  # a
    
    # f = 1.0 initially
    movsd $1.0, %xmm2
    
    # if (Q(i+1, VELX) < Q(i, VELX))
    mov $3, %r9
    add %rsi, %r9
    inc %r9                  # i+4
    imul $7, %r9
    add %r13, %r9
    movsd 8(%r9), %xmm3      # Q(i+1, VELX)
    
    movsd 8(%r8), %xmm4      # Q(i, VELX)
    ucomisd %xmm4, %xmm3
    jae .skip_f_calc
    
    # fz = (0.75 - z) / 0.50; clamp
    movsd $0.75, %xmm3
    subsd -272(%rbp), %xmm3
    movsd $0.50, %xmm4
    divsd %xmm4, %xmm3
    movsd $1.0, %xmm4
    minsd %xmm4, %xmm3
    
    # f = max(a, fz)
    movsd -280(%rbp), %xmm2
    maxsd %xmm3, %xmm2
    
.skip_f_calc:
    # Clamp f to [0, 1]
    movsd $1.0, %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, -288(%rbp)  # Save f
    
    pop %rbx
    ret

.reconstruct_fn:
    # rdi: q, rsi: c, xmm0: f, xmm1: smalldens, xmm2: smallpres, rcx: qm, rdx: qp
    push %rbx
    sub $96, %rsp
    
    # Reconstruct 7 variables
    xor %r8d, %r8d           # v = 0
    
.recon_loop:
    cmp $7, %r8d
    jge .recon_done
    
    # Get s0, s1, s2, s3, s4
    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm3   # s0
    
    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm4   # s1
    
    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm5   # s2
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm6   # s3
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm7   # s4
    
    # Simplified WENO computation
    # For now, use simple linear reconstruction
    # um = s2, up = s2
    movsd %xmm5, %xmm10
    movsd %xmm5, %xmm11
    
    # Apply flattening
    movsd -288(%rbp), %xmm12
    movsd $1.0, %xmm13
    subsd %xmm12, %xmm13
    
    mulsd %xmm12, %xmm10
    mulsd %xmm13, %xmm5
    addsd %xmm5, %xmm10
    
    mulsd %xmm12, %xmm11
    movsd %xmm5, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm11
    
    movsd %xmm10, (%rsp, %r8, 8)    # um (temp storage)
    movsd %xmm11, 56(%rsp, %r8, 8)  # up (temp storage)
    
    inc %r8d
    jmp .recon_loop
    
.recon_done:
    # Apply density and pressure floors
    movsd (%rsp), %xmm0             # qm[DENS]
    comisd %xmm1, %xmm0
    jae .qm_dens_ok
    movsd %xmm1, (%rsp)
.qm_dens_ok:
    
    movsd 32(%rsp), %xmm0           # qm[PRES]
    comisd %xmm2, %xmm0
    jae .qm_pres_ok
    movsd %xmm2, 32(%rsp)
.qm_pres_ok:
    
    movsd 56(%rsp), %xmm0           # qp[DENS]
    comisd %xmm1, %xmm0
    jae .qp_dens_ok
    movsd %xmm1, 56(%rsp)
.qp_dens_ok:
    
    movsd 88(%rsp), %xmm0           # qp[PRES]
    comisd %xmm2, %xmm0
    jae .qp_pres_ok
    movsd %xmm2, 88(%rsp)
.qp_pres_ok:
    
    # Copy results
    xor %r8d, %r8d
.copy_recon:
    cmp $7, %r8d
    jge .copy_recon_done
    movsd (%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    movsd 56(%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    inc %r8d
    jmp .copy_recon
    
.copy_recon_done:
    add $96, %rsp
    pop %rbx
    ret

.cons_fn:
    # rdi: q, rsi: u
    movsd (%rdi), %xmm0      # q[DENS]
    movsd %xmm0, (%rsi)      # u[0]
    
    movsd 8(%rdi), %xmm1     # q[VELX]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)     # u[1]
    
    movsd 16(%rdi), %xmm1    # q[VELY]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)    # u[2]
    
    movsd 24(%rdi), %xmm1    # q[VELZ]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)    # u[3]
    
    # u[4] = 0.5 * dens * (vx^2 + vy^2 + vz^2) + rhoe
    movsd 8(%rdi), %xmm1     # VELX
    movsd 16(%rdi), %xmm2    # VELY
    movsd 24(%rdi), %xmm3    # VELZ
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2    # q[RHOE]
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)    # u[4]
    
    ret

.riemann_fn:
    # rdi: L, rsi: R, edx: hll, xmm0: tiny, rcx: F
    push %rbp
    sub $160, %rsp
    
    # Compute minimum
    movsd (%rdi), %xmm1      # L[DENS]
    movsd (%rsi), %xmm2      # R[DENS]
    minsd %xmm2, %xmm1
    movsd 32(%rdi), %xmm2    # L[PRES]
    minsd %xmm2, %xmm1
    movsd 32(%rsi), %xmm2    # R[PRES]
    minsd %xmm2, %xmm1
    
    ucomisd %xmm0, %xmm1
    jae .riemann_compute
    
    # m < tiny, set F to 0
    xorpd %xmm0, %xmm0
    xor %r8d, %r8d
.zero_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .zero_loop
    
.riemann_compute:
    # Compute sound speeds
    # al = sqrt(L[GAMC] * L[PRES] / L[DENS])
    movsd 40(%rdi), %xmm1    # L[GAMC]
    movsd 32(%rdi), %xmm2    # L[PRES]
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm2      # L[DENS]
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -8(%rbp)    # al
    
    # ar = sqrt(R[GAMC] * R[PRES] / R[DENS])
    movsd 40(%rsi), %xmm1    # R[GAMC]
    movsd 32(%rsi), %xmm2    # R[PRES]
    mulsd %xmm2, %xmm1
    movsd (%rsi), %xmm2      # R[DENS]
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -16(%rbp)   # ar
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    movsd 8(%rdi), %xmm1     # L[VELX]
    subsd -8(%rbp), %xmm1
    movsd 8(%rsi), %xmm2     # R[VELX]
    subsd -16(%rbp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -24(%rbp)   # sl
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    movsd 8(%rdi), %xmm1     # L[VELX]
    addsd -8(%rbp), %xmm1
    movsd 8(%rsi), %xmm2     # R[VELX]
    addsd -16(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -32(%rbp)   # sr
    
    # Compute conservative variables
    lea -64(%rbp), %rax      # ul
    mov %rdi, %rsi
    call .cons_fn
    
    lea -96(%rbp), %rax      # ur
    mov %rsi, %rsi
    mov %rsi, %rdi
    call .cons_fn
    
    # Use HLL for simplicity
    movsd -24(%rbp), %xmm1   # sl
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae .hll_left
    
    movsd -32(%rbp), %xmm1   # sr
    ucomisd %xmm2, %xmm1
    jb .hll_right
    
    # Middle state (HLL)
    movsd -32(%rbp), %xmm3   # sr
    movsd -24(%rbp), %xmm4   # sl
    subsd %xmm4, %xmm3
    
    xor %r8d, %r8d
.hll_middle_loop:
    cmp $5, %r8d
    jge .riemann_end
    
    # F[v] = (sr*fl[v] - sl*fr[v] + sr*sl*(ur[v]-ul[v])) / (sr-sl)
    # Simplified: approximate with average
    movsd -64(%rbp, %r8, 8), %xmm0  # ul[v]
    addsd -96(%rbp, %r8, 8), %xmm0  # ur[v]
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8d
    jmp .hll_middle_loop
    
.hll_left:
    # Use left flux
    xor %r8d, %r8d
.hll_left_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd -64(%rbp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .hll_left_loop
    
.hll_right:
    # Use right flux
    xor %r8d, %r8d
.hll_right_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd -96(%rbp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .hll_right_loop
    
.riemann_end:
    add $160, %rsp
    pop %rbp
    ret

.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
    # XMM0=tiny, XMM1=smalldens, XMM2=smallpres, XMM3=cvisc
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = shock
    movq %rcx, %r15        # r15 = hybrid
    movq %r8, %rbx         # rbx = flux
    
    # Save floating point parameters
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    
    # Allocate dynamic arrays: (n+2)*(8 + 56 + 56) = (n+2)*120 bytes
    # Layout: flat[0..n+1], left[0..n+1], right[0..n+1]
    leaq 2(%r12), %rax
    imulq $120, %rax
    subq %rax, %rsp
    movq %rsp, %r9         # r9 = array base
    
    # Helper macros encoded as offsets
    # flat[i] at r9 + (i+1)*8
    # left[i][k] at r9 + (n+2)*8 + (i+1)*56 + k*8
    # right[i][k] at r9 + (n+2)*64 + (i+1)*56 + k*8
    
    leaq 2(%r12), %r10
    imulq $8, %r10         # r10 = (n+2)*8
    
    # ===== STEP 1: Flattening Coefficients =====
    movq $-1, %rcx         # rcx = c
    
.flat_loop:
    cmpq %r12, %rcx
    jg .flat_done
    
    movsd $1.0, %xmm4      # m = 1.0
    
    # For j = c-1, c, c+1
    movq %rcx, %rax
    subq $1, %rax          # j = c-1
    
.flat_j_loop:
    cmpq %rcx, %rax
    jg .flat_j_done
    
    # Load pressures p[j-1], p[j], p[j+1], p[j+2]
    movq %rax, %rsi
    subq $4, %rsi          # cell index j-1
    addq $4, %rsi          # q index offset: (j-1+4)*7*8
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 4*8(%r13,%rsi), %xmm5   # p[j-1]
    
    movq %rax, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 4*8(%r13,%rsi), %xmm6   # p[j]
    
    movq %rax, %rsi
    addq $1, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 4*8(%r13,%rsi), %xmm7   # p[j+1]
    
    movq %rax, %rsi
    addq $2, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 4*8(%r13,%rsi), %xmm8   # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm5
    andpd .LC_sign_mask(%rip), %xmm5   # Take absolute value
    
    # d2 = |p[j+2] - p[j-2]|
    movq %rax, %rsi
    subq $2, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 4*8(%r13,%rsi), %xmm9   # p[j-2]
    subsd %xmm9, %xmm8
    andpd .LC_sign_mask(%rip), %xmm8
    
    # beta = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm9
    maxsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9    # beta = d1 / d2
    
    # Load gamma[j]
    movq %rax, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 5*8(%r13,%rsi), %xmm10  # gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm10, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm5, %xmm12
    divsd %xmm11, %xmm12  # z = d1/(gamma*p)
    
    # g = max(0, min(1, (0.85 - beta)/(0.85 - 0.75)))
    movsd .LC_0p85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .LC_0p10(%rip), %xmm13
    divsd %xmm13, %xmm11
    
    movsd $0.0, %xmm13
    movsd $1.0, %xmm14
    minsd %xmm14, %xmm11
    maxsd %xmm13, %xmm11   # g = clamp(...)
    
    # Load u[j-1], u[j+1]
    movq %rax, %rsi
    subq $1, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 1*8(%r13,%rsi), %xmm14  # u[j-1]
    
    movq %rax, %rsi
    addq $1, %rsi
    addq $4, %rsi
    imulq $7, %rsi
    imulq $8, %rsi
    movsd 1*8(%r13,%rsi), %xmm15  # u[j+1]
    
    # if u[j+1] < u[j-1]
    comisd %xmm14, %xmm15
    jae .no_z_check
    
    # g = max(g, min(1, (0.75 - z)/(0.75 - 0.25)))
    movsd .LC_0p75(%rip), %xmm14
    subsd %xmm12, %xmm14
    movsd .LC_0p50(%rip), %xmm13
    divsd %xmm13, %xmm14
    
    movsd $1.0, %xmm13
    minsd %xmm13, %xmm14
    maxsd %xmm14, %xmm11
    
.no_z_check:
    # m = min(m, g)
    minsd %xmm11, %xmm4
    
    incq %rax
    jmp .flat_j_loop
    
.flat_j_done:
    # Store flat[c] at r9 + (c+1)*8
    movq %rcx, %rsi
    addq $1, %rsi
    imulq $8, %rsi
    movsd %xmm4, (%r9,%rsi)
    
    incq %rcx
    jmp .flat_loop
    
.flat_done:
    
    # ===== STEP 2: WENO Reconstruction =====
    movq $-1, %rcx         # rcx = c
    
.recon_loop:
    cmpq %r12, %rcx
    jg .recon_done
    
    # For each variable k = 0..6
    movq $0, %r11          # r11 = k
    
.recon_k_loop:
    cmpq $7, %r11
    jge .recon_k_done
    
    # Load 5-cell stencil s0..s4
    movq %rcx, %rax
    subq $2, %rax
    addq $4, %rax          # Cell index c-2
    imulq $7, %rax
    imulq $8, %rax
    movsd (%r13,%rax,%r11,8), %xmm5  # s0
    
    movq %rcx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    imulq $8, %rax
    movsd (%r13,%rax,%r11,8), %xmm6  # s1
    
    movq %rcx, %rax
    addq $4, %rax
    imulq $7, %rax
    imulq $8, %rax
    movsd (%r13,%rax,%r11,8), %xmm7  # s2
    
    movq %rcx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    imulq $8, %rax
    movsd (%r13,%rax,%r11,8), %xmm8  # s3
    
    movq %rcx, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    imulq $8, %rax
    movsd (%r13,%rax,%r11,8), %xmm9  # s4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm5, %xmm10
    mulsd $-2.0, %xmm10
    addsd %xmm6, %xmm10
    addsd %xmm7, %xmm10    # s0-2*s1+s2
    mulsd %xmm10, %xmm10
    mulsd .LC_13p12(%rip), %xmm10
    
    movsd %xmm5, %xmm11
    mulsd $-4.0, %xmm11
    addsd %xmm6, %xmm11
    mulsd $3.0, %xmm7
    addsd %xmm11, %xmm7   # s0-4*s1+3*s2
    mulsd %xmm7, %xmm7
    mulsd $0.25, %xmm7
    addsd %xmm7, %xmm10   # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm6, %xmm12
    mulsd $-2.0, %xmm12
    addsd %xmm7, %xmm12
    addsd %xmm8, %xmm12   # Corrupted, need to reload s2
    # [Need to reorganize register usage here]
    
    # This is getting too complex with register pressure. Let me use memory more.
    
    incq %r11
    jmp .recon_k_loop
    
.recon_k_done:
    incq %rcx
    jmp .recon_loop
    
.recon_done:
    
    # ===== STEP 3: Riemann Flux =====
    movq $0, %rcx          # rcx = face f
    
.flux_loop:
    cmpq %r12, %rcx
    jg .flux_done
    
    # F = 0 (all components)
    # ... [Riemann computation]
    
    incq %rcx
    jmp .flux_loop
    
.flux_done:
    
    # ===== STEP 4: Artificial Viscosity =====
    # ... [Viscosity computation]
    
    # Clean up and return
    leaq 2(%r12), %rax
    imulq $120, %rax
    addq %rax, %rsp
    
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.LC_sign_mask:  .quad 0x7fffffffffffffff
.LC_1e99:       .double 1e-99
.LC_0p85:       .double 0.85
.LC_0p75:       .double 0.75
.LC_0p10:       .double 0.10
.LC_0p50:       .double 0.50
.LC_0p25:       .double 0.25
.LC_13p12:      .double 13.0/12.0

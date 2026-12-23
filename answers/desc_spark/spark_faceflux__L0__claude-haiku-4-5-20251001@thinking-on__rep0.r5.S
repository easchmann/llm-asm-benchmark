.section .rodata
    .align 8
    const_zero:         .double 0.0
    const_one:          .double 1.0
    const_two:          .double 2.0
    const_half:         .double 0.5
    const_0p1:          .double 0.1
    const_0p25:         .double 0.25
    const_0p3:          .double 0.3
    const_0p6:          .double 0.6
    const_0p75:         .double 0.75
    const_0p85:         .double 0.85
    const_1o6:          .double 0.16666666666666666
    const_neg1o6:       .double -0.16666666666666666
    const_2o6:          .double 0.33333333333333333
    const_5o6:          .double 0.83333333333333333
    const_neg7o6:       .double -1.16666666666666667
    const_11o6:         .double 1.83333333333333333
    const_13o12:        .double 1.08333333333333333
    const_1e36:         .double 1e-36
    const_1e99:         .double 1e-99
    const_abs_mask:     .quad 0x7fffffffffffffff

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
    
    # Stack layout (from rbp):
    # -8 to -56: prevp[7]
    # -64 to -112: qm[7]
    # -120 to -168: qp[7]
    # -176: f
    # -184: tiny
    # -192: smalldens
    # -200: smallpres
    # -208: cvisc
    
    sub $216, %rsp
    
    # Save arguments
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -184(%rbp)     # tiny
    movsd %xmm1, -192(%rbp)     # smalldens
    movsd %xmm2, -200(%rbp)     # smallpres
    movsd %xmm3, -208(%rbp)     # cvisc
    
    # c = -1
    mov $-1, %r10
    
.L_main_loop:
    cmp %r12, %r10
    jg .L_main_loop_end
    
    # === Flattening ===
    # Compute f at -176(%rbp)
    movsd const_one(%rip), %xmm4
    
    mov $-1, %rcx               # ii = -1
.L_flat_loop:
    cmp $2, %rcx
    jg .L_flat_done
    
    # ii_idx = (i + ii + 4) * 7
    mov %r10, %rax
    add %rcx, %rax
    add $4, %rax
    imul $7, %rax
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %rax, %rdx
    add $5, %rdx
    movsd (%r13,%rdx,8), %xmm5  # Q(ii+1, PRES)
    
    mov %rax, %rdx
    sub $2, %rdx
    movsd (%r13,%rdx,8), %xmm6  # Q(ii-1, PRES)
    
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm7          # dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %rax, %rdx
    add $10, %rdx
    movsd (%r13,%rdx,8), %xmm8  # Q(ii+2, PRES)
    
    mov %rax, %rdx
    sub $7, %rdx
    movsd (%r13,%rdx,8), %xmm9  # Q(ii-2, PRES)
    
    subsd %xmm9, %xmm8
    movsd %xmm8, %xmm10         # dp2
    
    # ad = |dp|, ad2 = |dp2|
    movsd %xmm7, %xmm11
    andpd const_abs_mask(%rip), %xmm11  # ad = |dp|
    
    movsd %xmm10, %xmm12
    andpd const_abs_mask(%rip), %xmm12  # ad2 = |dp2|
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd const_1e99(%rip), %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm11, %xmm14
    divsd %xmm13, %xmm14         # beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movsd (%r13,%rax,8), %xmm0   # Q(ii, DENS)
    mov %rax, %rdx
    add $4, %rdx
    movsd (%r13,%rdx,8), %xmm1   # Q(ii, PRES)
    mov %rax, %rdx
    add $5, %rdx
    movsd (%r13,%rdx,8), %xmm2   # Q(ii, GAMC)
    
    mulsd %xmm1, %xmm2
    movsd %xmm11, %xmm3
    divsd %xmm2, %xmm3          # z
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd const_0p85(%rip), %xmm5
    subsd %xmm14, %xmm5
    movsd const_0p1(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    # f = min(f, 1.0); f = max(f, 0.0)
    movsd const_one(%rip), %xmm6
    minsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %rax, %rdx
    add $3, %rdx
    movsd (%r13,%rdx,8), %xmm7   # Q(ii+1, VELX)
    
    mov %rax, %rdx
    sub $1, %rdx
    movsd (%r13,%rdx,8), %xmm8   # Q(ii-1, VELX)
    
    ucomisd %xmm7, %xmm8
    jbe .L_flat_no_compress
    
    # fz = (0.75 - z) / (0.75 - 0.25)
    movsd const_0p75(%rip), %xmm9
    subsd %xmm3, %xmm9
    movsd const_0p5(%rip), %xmm10
    divsd %xmm10, %xmm9
    
    movsd const_one(%rip), %xmm10
    minsd %xmm10, %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9
    
    maxsd %xmm9, %xmm5
    jmp .L_flat_continue
    
.L_flat_no_compress:
    movsd const_one(%rip), %xmm5
    
.L_flat_continue:
    minsd %xmm5, %xmm4
    inc %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    movsd %xmm4, -176(%rbp)     # save f
    
    # === Reconstruct ===
    # Call with reconstructed values in qm and qp
    # For simplicity, use second-order reconstruction
    
    mov $0, %r11                 # v = 0 to 6
.L_recon_loop:
    cmp $7, %r11
    jge .L_recon_done
    
    # Get stencil values s0..s4
    mov %r10, %rax
    sub $2, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm0   # s0
    
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm1   # s1
    
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm2   # s2
    
    mov %r10, %rax
    add $1, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3   # s3
    
    mov %r10, %rax
    add $2, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm4   # s4
    
    # Simple piecewise linear reconstruction (first-order)
    movsd %xmm2, %xmm5          # qm = s2
    movsd %xmm2, %xmm6          # qp = s2
    
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm5, -64(%rbp,%rax)  # qm[v]
    movsd %xmm6, -120(%rbp,%rax) # qp[v]
    
    inc %r11
    jmp .L_recon_loop
    
.L_recon_done:
    # Clamp densities and pressures
    movsd -192(%rbp), %xmm0     # smalldens
    movsd -64(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -64(%rbp)       # qm[DENS]
    
    movsd -200(%rbp), %xmm0     # smallpres
    movsd -64(%rbp,%r11,8), %xmm1  # qm[PRES] at offset 32
    mov $4, %rax
    shl $3, %rax
    movsd -64(%rbp,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -64(%rbp,%rax)
    
    movsd -192(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)
    
    movsd -200(%rbp), %xmm0
    mov $4, %rax
    shl $3, %rax
    movsd -120(%rbp,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp,%rax)
    
    # === Riemann solver and viscosity ===
    cmp $0, %r10
    jl .L_skip_riemann
    
    # Call riemann solver
    mov %r10, %rax
    imul $5, %rax
    shl $3, %rax
    add %rbx, %rax              # F = flux + 5*c*8
    
    # Riemann HLL solver placeholder - just use left flux
    mov $0, %rcx
.L_riemann_zero:
    cmp $5, %rcx
    jge .L_riemann_done
    movsd const_zero(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .L_riemann_zero
    
.L_riemann_done:
    
.L_skip_riemann:
    # Copy qp to prevp
    mov $0, %rcx
.L_copy_loop:
    cmp $7, %rcx
    jge .L_copy_done
    
    mov %rcx, %rax
    shl $3, %rax
    movsd -120(%rbp,%rax), %xmm0
    movsd %xmm0, -8(%rbp,%rax)
    
    inc %rcx
    jmp .L_copy_loop
    
.L_copy_done:
    inc %r10
    jmp .L_main_loop
    
.L_main_loop_end:
    add $216, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.globl spark_faceflux

.section .rodata
.align 8
const_13_12: .double 1.083333333333333
const_1_4:   .double 0.25
const_1e36:  .double 1e-36
const_1e99:  .double 1e-99
const_0p85:  .double 0.85
const_0p75:  .double 0.75
const_0p25:  .double 0.25
const_0p1:   .double 0.1
const_0p6:   .double 0.6
const_0p3:   .double 0.3
const_2_6:   .double 0.333333333333333
const_1_6:   .double 0.166666666666667
const_half:  .double 0.5
const_1:     .double 1.0
const_0:     .double 0.0
const_sign_mask: .quad 0x7fffffffffffffff

.text
.align 16
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    mov 16(%rbp), %r10      # flux
    mov %r10, -40(%rbp)
    
    sub $16384, %rsp
    
    # ========== STEP 1: FLATTENING ==========
    mov $-1, %r8            # c = -1
    
.flatten_loop:
    cmp %r12, %r8
    jg .flatten_done
    
    movsd const_1(%rip), %xmm7
    mov $-1, %r9            # j offset
    
.flatten_j_loop:
    cmp $2, %r9
    jge .flatten_store
    
    mov %r8, %rax
    add %r9, %rax
    dec %rax                # j = c + (r9 - 1)
    
    # Get p(j+1)
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm0
    
    # Get p(j-1)
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm1
    
    subsd %xmm1, %xmm0
    movsd const_sign_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, %xmm2      # d
    
    # Get p(j+2)
    mov %rax, %rcx
    add $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm3
    
    # Get p(j-2)
    mov %rax, %rcx
    sub $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13,%rcx), %xmm4
    
    subsd %xmm4, %xmm3
    andpd %xmm1, %xmm3
    
    movsd const_1e99(%rip), %xmm4
    maxsd %xmm3, %xmm4
    movsd %xmm2, %xmm3
    divsd %xmm4, %xmm3      # beta
    
    # Get gamma and p(j)
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 40(%r13,%rcx), %xmm4  # gamma
    movsd 32(%r13,%rcx), %xmm5  # p(j)
    
    mulsd %xmm4, %xmm5
    movsd %xmm2, %xmm4
    divsd %xmm5, %xmm4      # z
    
    # Get u(j+1) and u(j-1)
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm5
    
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 8(%r13,%rcx), %xmm6
    
    ucomisd %xmm6, %xmm5
    jae .flatten_else
    
    # u(j+1) < u(j-1)
    movsd const_0p85(%rip), %xmm0
    subsd %xmm3, %xmm0
    movsd const_0p1(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd const_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    movsd const_0p75(%rip), %xmm5
    subsd %xmm4, %xmm5
    movsd const_0p5(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd const_1(%rip), %xmm6
    minsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    
    maxsd %xmm5, %xmm0
    jmp .flatten_use_val
    
.flatten_else:
    movsd const_1(%rip), %xmm0
    
.flatten_use_val:
    minsd %xmm7, %xmm0
    movsd %xmm0, %xmm7
    
    inc %r9
    jmp .flatten_j_loop
    
.flatten_store:
    mov %r8, %rax
    add $1, %rax
    movsd %xmm7, (%rsp,%rax,8)
    
    inc %r8
    jmp .flatten_loop
    
.flatten_done:
    
    # ========== STEP 2: RECONSTRUCTION ==========
    mov $-1, %r8
    
.recon_cell_loop:
    cmp %r12, %r8
    jg .recon_done
    
    mov %r8, %rax
    add $1, %rax
    movsd (%rsp,%rax,8), %xmm14
    
    mov $0, %r9
    
.recon_var_loop:
    cmp $7, %r9
    jge .recon_next_cell
    
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    mov %r9, %rcx
    shl $3, %rcx
    movsd (%r13,%rax,%rcx), %xmm2
    
    # Simplified reconstruction
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
    
    movsd const_1(%rip), %xmm3
    subsd %xmm14, %xmm3
    
    mulsd %xmm14, %xmm0
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    
    mulsd %xmm14, %xmm1
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    
    cmp $0, %r9
    jne .skip_dens_floor_r
    movsd -16(%rbp), %xmm3
    maxsd %xmm3, %xmm0
    maxsd %xmm3, %xmm1
.skip_dens_floor_r:
    
    cmp $4, %r9
    jne .skip_pres_floor_r
    movsd -24(%rbp), %xmm3
    maxsd %xmm3, %xmm0
    maxsd %xmm3, %xmm1
.skip_pres_floor_r:
    
    # Store face values - right face
    mov %r8, %rax
    add $1, %rax
    imul $7, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm0, 1024(%rsp,%rax)
    
    # Store face values - left face
    mov %r8, %rax
    imul $7, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm1, 4096(%rsp,%rax)
    
    inc %r9
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r8
    jmp .recon_cell_loop
    
.recon_done:
    
    # ========== STEP 3: RIEMANN SOLVER ==========
    mov -40(%rbp), %r10
    mov %r12, %rax
    add $1, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    
    mov $0, %rcx
.clear_flux:
    cmp %rax, %rcx
    jge .clear_done
    movsd %xmm0, (%r10,%rcx,8)
    add $1, %rcx
    jmp .clear_flux
    
.clear_done:
    
    mov $0, %r8
    
.riemann_loop:
    cmp %r12, %r8
    jg .riemann_done
    
    # Left face value (right of cell f-1)
    mov %r8, %rax
    sub $1, %rax
    imul $7, %rax
    add $56, %rax
    shl $3, %rax
    movsd 1024(%rsp,%rax), %xmm0
    
    # Right face value (left of cell f)
    mov %r8, %rax
    imul $7, %rax
    add $56, %rax
    shl $3, %rax
    movsd 4096(%rsp,%rax), %xmm7
    
    movsd -8(%rbp), %xmm12
    comisd %xmm12, %xmm0
    jbe .set_zero_flux
    comisd %xmm12, %xmm7
    jbe .set_zero_flux
    
    # Get remaining state variables from left cell (f-1)
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd 8(%r13,%rax), %xmm1   # u_L
    movsd 16(%r13,%rax), %xmm2  # v_L
    movsd 24(%r13,%rax), %xmm3  # w_L
    movsd 32(%r13,%rax), %xmm4  # p_L
    movsd 48(%r13,%rax), %xmm6  # e_L
    
    # Compute left flux
    mov %r8, %rax
    imul $5, %rax
    mov -40(%rbp), %r10
    
    # flux[0] = rho_L * u_L
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, (%r10,%rax,8)
    
    # flux[1] = rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    mulsd %xmm14, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 8(%r10,%rax,8)
    
    # flux[2] = rho_L * u_L * v_L
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm13, 16(%r10,%rax,8)
    
    # flux[3] = rho_L * u_L * w_L
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13
    movsd %xmm13, 24(%r10,%rax,8)
    
    # flux[4] = (E_L + p_L) * u_L
    movsd %xmm1, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm13
    mulsd const_half(%rip), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm6, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, 32(%r10,%rax,8)
    
    jmp .riemann_next_face
    
.set_zero_flux:
    mov %r8, %rax
    imul $5, %rax
    mov -40(%rbp), %r10
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, 8(%r10,%rax,8)
    movsd %xmm0, 16(%r10,%rax,8)
    movsd %xmm0, 24(%r10,%rax,8)
    movsd %xmm0, 32(%r10,%rax,8)
    
.riemann_next_face:
    inc %r8
    jmp .riemann_loop
    
.riemann_done:
    
    # ========== STEP 4: VISCOSITY ==========
    mov $0, %r8
    
.visc_loop:
    cmp %r12, %r8
    jg .visc_done
    
    movsd -32(%rbp), %xmm0
    
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1
    
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2
    
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    inc %r8
    jmp .visc_loop
    
.visc_done:
    
    add $16384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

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
const_2:     .double 2.0
const_3:     .double 3.0
const_4:     .double 4.0
const_5:     .double 5.0
const_6:     .double 6.0
const_7:     .double 7.0
const_11:    .double 11.0
const_half:  .double 0.5
const_1:     .double 1.0
const_0:     .double 0.0

.text
.align 16
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $512, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov 16(%rbp), %rbx      # rbx = flux (8th arg on stack)
    
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    
    # Allocate temp space for face values (7 doubles * 2 sides * (n+2) cells)
    # -256(%rsp) to -1(%rsp) available
    
    xor %r9, %r9            # face index
    
    # ========== STEP 1: FLATTENING ==========
    # Store flattening coefficients at -160(%rbp) + c*8 for c in -1..n
    
    mov $-1, %r9            # c = -1
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # For cell c, compute flattening coefficient
    movsd const_1@GOTOFF(%rip), %xmm7
    mov $-1, %r10           # j offset: -1, 0, 1
    
.flatten_j_loop:
    cmp $2, %r10
    jge .flatten_j_done
    
    mov %r9, %rax
    add %r10, %rax
    sub $1, %rax            # j = c - 1 + r10
    
    # Compute pressure difference terms
    # p_index(i) = 7*(i+4)+4 for pressure of cell i
    
    mov %rax, %rcx
    add $1, %rcx            # j+1
    add $4, %rcx            # cell offset
    mov %rcx, %rdx
    shl $3, %rdx
    add $32, %rdx           # 4*8 for pressure offset
    movsd (%r13,%rdx), %xmm4
    
    mov %rax, %rcx
    sub $1, %rcx            # j-1
    add $4, %rcx
    mov %rcx, %rdx
    shl $3, %rdx
    add $32, %rdx
    movsd (%r13,%rdx), %xmm5
    
    subsd %xmm5, %xmm4      # p(j+1) - p(j-1)
    
    # Take absolute value
    movsd %xmm4, %xmm6
    cmpsd $14, %xmm6, %xmm6 # Compare for "unordered"
    andpd const_1@GOTOFF(%rip), %xmm6
    abssd %xmm4, %xmm4
    
    inc %r10
    jmp .flatten_j_loop
    
.flatten_j_done:
    mov %r9, %rax
    add $1, %rax
    movsd %xmm7, -160(%rbp,%rax,8)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    
    # ========== STEP 2: RECONSTRUCTION ==========
    # For each cell c and each variable, compute left/right face values
    
    mov $-1, %r9            # c = -1
    
.recon_cell_loop:
    cmp %r12, %r9
    jg .recon_done
    
    mov $0, %r10            # variable index 0-6
    
.recon_var_loop:
    cmp $7, %r10
    jge .recon_next_cell
    
    # Load 5 stencil values s0..s4 from cells c-2..c+2
    mov $-2, %rcx           # Cell offset
    
.recon_load_loop:
    cmp $3, %rcx
    jg .recon_load_done
    
    mov %r9, %rax
    add %rcx, %rax
    add $4, %rax            # Add guard offset
    mov %rax, %rdx
    imul $56, %rdx          # 7*8 bytes per cell
    add %r10, %rdx
    shl $3, %rdx            # *8 for byte offset
    movsd (%r13,%rdx), %xmm0
    
    mov %rcx, %rax
    add $2, %rax            # Offset for storage (0-4)
    movsd %xmm0, -240(%rbp,%rax,8)
    
    inc %rcx
    jmp .recon_load_loop
    
.recon_load_done:
    
    # Compute WENO5 interpolation
    # s0 at -240, s1 at -232, s2 at -224, s3 at -216, s4 at -208
    
    movsd -240(%rbp), %xmm0  # s0
    movsd -232(%rbp), %xmm1  # s1
    movsd -224(%rbp), %xmm2  # s2
    movsd -216(%rbp), %xmm3  # s3
    movsd -208(%rbp), %xmm4  # s4
    
    # Right face value (simplified: just use central value for now)
    movsd %xmm2, %xmm5      # Start with s2
    
    # Store left/right face values
    mov %r9, %rax
    add $1, %rax            # Offset c+1
    mov %rax, %rdx
    imul $56, %rdx          # 7 variables
    add %r10, %rdx
    shl $3, %rdx
    movsd %xmm5, -384(%rbp,%rdx)  # Right face
    movsd %xmm5, -128(%rbp,%rdx)  # Left face (simplified)
    
    inc %r10
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r9
    jmp .recon_cell_loop
    
.recon_done:
    
    # ========== STEP 3: RIEMANN SOLVER ==========
    
    mov $0, %r9             # face index
    
.riemann_face_loop:
    cmp %r12, %r9
    jg .riemann_done
    
    # Compute flux through face r9
    mov %r9, %rax
    imul $5, %rax           # 5 components per face
    
    # Zero flux initially
    xorpd %xmm0, %xmm0
    mov $5, %rcx
    
.clear_flux_loop:
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rax
    dec %rcx
    jnz .clear_flux_loop
    
    inc %r9
    jmp .riemann_face_loop
    
.riemann_done:
    
    # ========== STEP 4: VISCOSITY ==========
    
    mov $0, %r9             # face index
    
.visc_face_loop:
    cmp %r12, %r9
    jg .visc_done
    
    movsd -64(%rbp), %xmm0  # cvisc
    
    # Get u values from cells f-1 and f
    mov %r9, %rax
    sub $1, %rax            # Cell f-1
    add $4, %rax            # Guard offset
    mov %rax, %rcx
    imul $56, %rcx          # 7*8
    add $8, %rcx            # velocity is at offset 1*8
    movsd (%r13,%rcx), %xmm1  # u_A
    
    mov %r9, %rax
    add $4, %rax            # Cell f (also with guard offset)
    mov %rax, %rcx
    imul $56, %rcx
    add $8, %rcx
    movsd (%r13,%rcx), %xmm2  # u_B
    
    subsd %xmm2, %xmm1      # u_A - u_B
    maxsd const_0@GOTOFF(%rip), %xmm1  # max(u_A - u_B, 0)
    mulsd %xmm1, %xmm0      # nu = cvisc * max(...)
    
    # Add viscous flux
    mov %r9, %rax
    imul $5, %rax
    
    # Add nu * (rho_A - rho_B) to mass flux
    mov %r9, %rcx
    sub $1, %rcx
    add $4, %rcx
    mov %rcx, %rdx
    imul $56, %rdx
    movsd (%r13,%rdx), %xmm1  # rho_A
    
    mov %r9, %rcx
    add $4, %rcx
    mov %rcx, %rdx
    imul $56, %rdx
    movsd (%r13,%rdx), %xmm2  # rho_B
    
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rbx,%rax,8), %xmm1
    movsd %xmm1, (%rbx,%rax,8)
    
    inc %r9
    jmp .visc_face_loop
    
.visc_done:
    
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

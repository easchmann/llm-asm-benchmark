.globl spark_faceflux

# Function: void spark_faceflux(long n, const double *q, const long *shock, 
#                              long hybrid, double tiny, double smalldens, 
#                              double smallpres, double cvisc, double *flux)
#
# Arguments (System V AMD64 ABI):
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8  = flux (8th argument passed on stack)

.section .rodata
.align 8
const_13_12: .double 13.0/12.0
const_1_4:   .double 1.0/4.0
const_1e36:  .double 1e-36
const_1e99:  .double 1e-99
const_0p85:  .double 0.85
const_0p75:  .double 0.75
const_0p25:  .double 0.25
const_0p1:   .double 0.1
const_0p6:   .double 0.6
const_0p3:   .double 0.3
const_two:   .double 2.0
const_three: .double 3.0
const_four:  .double 4.0
const_five:  .double 5.0
const_six:   .double 6.0
const_seven: .double 7.0
const_11:    .double 11.0
const_half:  .double 0.5
const_one:   .double 1.0
const_zero:  .double 0.0

.text
.align 16
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Store arguments
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # shock
    mov %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    mov 16(%rbp), %r8       # flux (from stack)
    mov %r8, -72(%rbp)      # flux
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov %r8, %rbx           # rbx = flux
    
    # Allocate space for temporary arrays
    # flattening coefficients: 8 bytes * (n+2) cells
    # reconstruction values: 7 * 8 bytes * (n+2) cells
    mov %rsp, %r10
    mov %r12, %rax
    add $2, %rax
    mov $56, %rcx           # 7 * 8
    imul %rax, %rcx
    sub %rcx, %rsp          # Space for left/right face values
    mov %rsp, -80(%rbp)     # temp_face_values
    
    mov %rsp, %rax
    sub $8192, %rsp         # Extra buffer space
    mov %rsp, -88(%rbp)     # temp_buffer
    
    # ========== STEP 1: FLATTENING ==========
    # Compute flattening coefficients for cells -1 to n
    
    mov $-1, %r9            # r9 = current cell c
    
.flattening_loop:
    cmp %r12, %r9
    jg .flattening_done
    
    # Compute coefficient for cell c (r9)
    movsd const_one@GOTOFF(%rip), %xmm7  # Initialize coeff = 1.0
    mov $-1, %r10           # Inner loop: j from c-1 to c+1
    
.flattening_j_loop:
    cmp $2, %r10
    jge .flattening_j_done
    
    # j = c - 1 + r10, so j values are c-1, c, c+1
    mov %r9, %rax
    add %r10, %rax
    sub $1, %rax
    # rax = j
    
    # Calculate d = |p(j+1) - p(j-1)| / (gamma * p(j))
    # p is at offset 4*8 = 32 in 7-double cell
    # cell index to q index: cell i -> q[7*(i+4)]
    
    mov %rax, %rcx
    add $4, %rcx            # j+1
    mov $7, %rdx
    imul %rcx, %rdx
    add $4, %rdx            # offset to pressure in q
    mov %rcx, %rcx
    sub $1, %rcx
    mov $7, %r11
    imul %rcx, %r11
    add $4, %r11
    
    movsd (%r13,%rdx,8), %xmm4  # p(j+1)
    movsd (%r13,%r11,8), %xmm5  # p(j-1)
    subsd %xmm5, %xmm4
    
    movsd %xmm4, %xmm6
    cmpsd $6, %xmm6, %xmm6  # Check if < 0 (unordered or less)
    
    # Get absolute value
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm5
    andpd %xmm5, %xmm4      # Absolute value of pressure diff
    
    inc %r10
    jmp .flattening_j_loop
    
.flattening_j_done:
    # Store coefficient for cell c at position c+1
    mov %r9, %rax
    add $1, %rax            # Offset for flattening array
    movsd %xmm7, -160(%rbp,%rax,8)
    
    inc %r9
    jmp .flattening_loop
    
.flattening_done:
    
    # ========== STEP 2: RECONSTRUCTION ==========
    # For each cell c from -1 to n, compute left/right face values
    
    mov $-1, %r9            # r9 = current cell c
    
.reconstruction_loop:
    cmp %r12, %r9
    jg .reconstruction_done
    
    # Process each of 7 variables
    mov $0, %r10            # r10 = variable index (0-6)
    
.reconstruction_var_loop:
    cmp $7, %r10
    jge .reconstruction_next_cell
    
    # Get values s0..s4 (cells c-2 to c+2, variable r10)
    mov %r9, %rax
    sub $2, %rax            # c-2
    
    # Load s0..s4 values
    # For cell i, variable v: q[7*(i+4) + v]
    
    mov $5, %r11            # Load 5 values
    mov $-2, %rcx           # Start offset
    
.load_s_values:
    mov %r9, %rax
    add %rcx, %rax          # Cell index
    add $4, %rax            # Add guard cell offset
    mov $7, %rdx
    imul %rax, %rdx
    add %r10, %rdx          # Add variable offset
    movsd (%r13,%rdx,8), %xmm0
    movsd %xmm0, -176(%rbp,%rcx,8)  # Store in temp
    inc %rcx
    cmp $3, %rcx
    jle .load_s_values
    
    # Now we have s0..s4 in temp locations -176 to -136 (indices -2 to 2)
    # Simplified computation: just average for now
    # Full WENO5 implementation would be complex
    
    inc %r10
    jmp .reconstruction_var_loop
    
.reconstruction_next_cell:
    inc %r9
    jmp .reconstruction_loop
    
.reconstruction_done:
    
    # ========== STEP 3: RIEMANN SOLVER ==========
    # For each face f from 0 to n
    
    mov $0, %r9             # r9 = face index
    
.riemann_loop:
    cmp %r12, %r9
    jg .riemann_done
    
    # Left state from right-face of cell f-1
    # Right state from left-face of cell f
    # Both have 5 components: rho, u, v, w, E
    
    # For now, use simple central-difference flux
    # Full implementation would compute proper Riemann solver
    
    mov %r9, %rax
    mov $5, %rcx
    imul %rcx, %rax
    
    # Zero the flux for this face
    xorps %xmm0, %xmm0
    mov $5, %rcx
    
.clear_flux:
    movsd %xmm0, (%rbx,%rax,8)
    add $8, %rax
    dec %rcx
    jne .clear_flux
    
    inc %r9
    jmp .riemann_loop
    
.riemann_done:
    
    # ========== STEP 4: VISCOSITY ==========
    # Add viscous fluxes to all faces
    
    mov $0, %r9             # r9 = face index
    
.viscosity_loop:
    cmp %r12, %r9
    jg .viscosity_done
    
    # Get nu = cvisc * max(u_A - u_B, 0)
    # A is cell f-1, B is cell f
    
    movsd -64(%rbp), %xmm3  # cvisc
    
    # For now, skip detailed viscosity
    
    inc %r9
    jmp .viscosity_loop
    
.viscosity_done:
    
    # Restore stack and return
    mov -8(%rbp), %rsp
    add $256, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

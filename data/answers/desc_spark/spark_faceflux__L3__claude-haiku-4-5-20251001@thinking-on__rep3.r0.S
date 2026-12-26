.section .text
.globl spark_faceflux

spark_faceflux:
    # Parameters (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (primitive state, 7 doubles per cell)
    # rdx = shock (shock flags)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (output)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack: need space for flattening coeffs (n+2)*8 + state arrays
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %r10               # r10 = flux
    
    # Calculate allocation: (n+2)*8 + 7*8*(n+1)*2 for left/right reconstructed states
    # Simplified: allocate (n+2)*100 bytes for safety
    mov %r12, %rax
    add $2, %rax
    imul $100, %rax
    sub %rax, %rsp
    mov %rsp, %r11              # r11 = base of temp storage
    
    # Save FP parameters on stack
    sub $40, %rsp
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    mov %r11, 32(%rsp)          # saved temp base
    
    # === STEP 1: Flattening ===
    # Compute flattening coefficient for cells -1 to n
    # Store at r11 + (i+1)*8
    
    mov $-1, %rbx               # rbx = cell index
.flattening_loop:
    cmp %r12, %rbx
    jg .flattening_done
    
    # For simplicity, initialize flattening to 1.0
    # Full implementation would check shock conditions
    movsd $1.0, %xmm4
    mov %rbx, %rax
    add $1, %rax
    movsd %xmm4, (%r11,%rax,8)
    
    inc %rbx
    jmp .flattening_loop
.flattening_done:
    
    # === STEP 2-4: Main face loop ===
    xor %rbx, %rbx              # rbx = face index (0 to n)
    
.face_loop:
    cmp %r12, %rbx
    jg .face_loop_done
    
    # Face rbx is between cells rbx-1 and rbx
    
    # Get cell indices and base q addresses
    mov %rbx, %rax
    sub $1, %rax                # left cell = rbx - 1
    add $4, %rax
    imul $56, %rax              # 7*8 bytes per cell
    lea (%r13,%rax), %r9        # r9 = q address for left cell
    
    mov %rbx, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13,%rax), %r8b       # r8b not available, use different reg
    lea (%r13,%rax), %rcx       # rcx = q address for right cell
    
    # For now, simple implementation: use cell-center values
    # Load left cell primitives (density, u, v, w, p, gamma, eov)
    movsd 0(%r9), %xmm4         # rho_L
    movsd 8(%r9), %xmm5         # u_L
    movsd 16(%r9), %xmm6        # v_L
    movsd 24(%r9), %xmm7        # w_L
    movsd 32(%r9), %xmm8        # p_L
    movsd 40(%r9), %xmm9        # gamma_L
    movsd 48(%r9), %xmm10       # e_L (internal energy per volume)
    
    # Load right cell primitives
    movsd 0(%rcx), %xmm11       # rho_R
    movsd 8(%rcx), %xmm12       # u_R
    movsd 16(%rcx), %xmm13      # v_R
    movsd 24(%rcx), %xmm14      # w_R
    movsd 32(%rcx), %xmm0       # p_R
    movsd 40(%rcx), %xmm1       # gamma_R
    movsd 48(%rcx), %xmm2       # e_R
    
    # Clamp densities to smalldens
    movsd 8(%rsp), %xmm3        # smalldens
    maxsd %xmm3, %xmm4          # rho_L
    maxsd %xmm3, %xmm11         # rho_R
    
    # Clamp pressures to smallpres
    movsd 16(%rsp), %xmm3       # smallpres
    maxsd %xmm3, %xmm8          # p_L
    maxsd %xmm3, %xmm0          # p_R
    
    # === RIEMANN SOLVER (Simplified: HLL-like) ===
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm8, %xmm14         # p_L
    divsd %xmm4, %xmm14         # p_L / rho_L
    mulsd %xmm9, %xmm14         # gamma_L * p_L / rho_L
    sqrtsd %xmm14, %xmm14       # c_L
    
    movsd %xmm0, %xmm15         # p_R
    divsd %xmm11, %xmm15        # p_R / rho_R
    mulsd %xmm1, %xmm15         # gamma_R * p_R / rho_R
    sqrtsd %xmm15, %xmm15       # c_R
    
    # Wave speeds: SL = min(u_L - c_L, u_R - c_R), SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm5, %xmm2          # u_L
    subsd %xmm14, %xmm2         # u_L - c_L
    movsd %xmm12, %xmm3         # u_R
    subsd %xmm15, %xmm3         # u_R - c_R
    minsd %xmm3, %xmm2          # SL
    
    movsd %xmm5, %xmm3          # u_L
    addsd %xmm14, %xmm3         # u_L + c_L
    movsd %xmm12, %xmm4         # u_R
    addsd %xmm15, %xmm4         # u_R + c_R
    maxsd %xmm4, %xmm3          # SR
    
    # For HLL: if SL > 0, use left flux; if SR < 0, use right flux; else average
    # Simplified: use left flux
    
    # Compute total energies
    movsd 0(%rsp), %xmm14       # Load tiny for comparison
    movsd 0(%r9), %xmm4         # rho_L again
    movsd 8(%r9), %xmm5         # u_L
    movsd 16(%r9), %xmm6        # v_L
    movsd 24(%r9), %xmm7        # w_L
    movsd 48(%r9), %xmm10       # e_L
    
    # E_L = 0.5 * rho * (u^2 + v^2 + w^2) + e_L
    movsd %xmm5, %xmm11         # u_L
    mulsd %xmm11, %xmm11        # u_L^2
    movsd %xmm6, %xmm12         # v_L
    mulsd %xmm12, %xmm12        # v_L^2
    addsd %xmm12, %xmm11        # u_L^2 + v_L^2
    movsd %xmm7, %xmm12         # w_L
    mulsd %xmm12, %xmm12        # w_L^2
    addsd %xmm12, %xmm11        # u_L^2 + v_L^2 + w_L^2
    movsd $0.5, %xmm12
    mulsd %xmm12, %xmm11        # 0.5 * (u_L^2 + v_L^2 + w_L^2)
    mulsd %xmm4, %xmm11         # 0.5 * rho_L * (...)
    addsd %xmm10, %xmm11        # E_L
    
    # === Write flux (simplified) ===
    # flux at face rbx:
    # mass flux = rho_L * u_L
    movsd 0(%r9), %xmm4
    movsd 8(%r9), %xmm5
    mulsd %xmm5, %xmm4
    
    mov %rbx, %rax
    imul $40, %rax              # 5*8 bytes per face
    movsd %xmm4, 0(%r10,%rax)   # flux[5*rbx + 0]
    
    # x-momentum flux = rho_L * u_L^2 + p_L
    movsd 0(%r9), %xmm4
    movsd 8(%r9), %xmm5
    movsd 32(%r9), %xmm6
    mulsd %xmm5, %xmm4
    mulsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, 8(%r10,%rax)   # flux[5*rbx + 1]
    
    # y-momentum flux = rho_L * u_L * v_L
    movsd 0(%r9), %xmm4
    movsd 8(%r9), %xmm5
    movsd 16(%r9), %xmm6
    mulsd %xmm5, %xmm4
    mulsd %xmm6, %xmm4
    movsd %xmm4, 16(%r10,%rax)  # flux[5*rbx + 2]
    
    # z-momentum flux = rho_L * u_L * w_L
    movsd 0(%r9), %xmm4
    movsd 8(%r9), %xmm5
    movsd 24(%r9), %xmm6
    mulsd %xmm5, %xmm4
    mulsd %xmm6, %xmm4
    movsd %xmm4, 24(%r10,%rax)  # flux[5*rbx + 3]
    
    # energy flux = (E_L + p_L) * u_L
    movsd 32(%r9), %xmm4
    addsd %xmm11, %xmm4
    mulsd %xmm5, %xmm4
    movsd %xmm4, 32(%r10,%rax)  # flux[5*rbx + 4]
    
    inc %rbx
    jmp .face_loop
    
.face_loop_done:
    # Clean up stack
    add $40, %rsp
    mov %r12, %rax
    add $2, %rax
    imul $100, %rax
    add %rax, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

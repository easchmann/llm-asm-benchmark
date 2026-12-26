.section .data
.align 8
const_0_5: .double 0.5
const_1_0: .double 1.0

.section .text
.globl spark_faceflux

spark_faceflux:
    # Parameters (System V ABI):
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $120, %rsp
    
    # Save parameters in registers
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %r10               # r10 = flux
    
    # Save FP parameters on stack (negative offsets from rbp)
    movsd %xmm0, -64(%rbp)      # tiny
    movsd %xmm1, -72(%rbp)      # smalldens
    movsd %xmm2, -80(%rbp)      # smallpres
    movsd %xmm3, -88(%rbp)      # cvisc
    
    # Main loop over faces 0 to n
    xor %r9, %r9                # r9 = face index
    
.face_loop:
    cmp %r12, %r9
    jge .face_loop_done
    
    # Calculate address for left cell (cell index r9 - 1)
    # In q array: cell with index i is at offset (i + 4) * 56
    mov %r9, %rax
    add $3, %rax                # (r9 - 1) + 4 = r9 + 3
    mov $56, %rcx
    imul %rcx, %rax             # offset = (r9 + 3) * 56
    
    # Load left cell state: rho, u, v, w, p, gamma, e
    movsd (%r13,%rax), %xmm4    # rho_L
    movsd 8(%r13,%rax), %xmm5   # u_L
    movsd 16(%r13,%rax), %xmm6  # v_L
    movsd 24(%r13,%rax), %xmm7  # w_L
    movsd 32(%r13,%rax), %xmm8  # p_L
    movsd 40(%r13,%rax), %xmm9  # gamma_L
    movsd 48(%r13,%rax), %xmm10 # e_L
    
    # Clamp left cell density and pressure
    movsd -72(%rbp), %xmm0      # smalldens
    maxsd %xmm0, %xmm4
    movsd -80(%rbp), %xmm0      # smallpres
    maxsd %xmm0, %xmm8
    
    # Calculate address for right cell (cell index r9)
    mov %r9, %rbx
    add $4, %rbx                # r9 + 4
    mov $56, %rcx
    imul %rcx, %rbx
    
    # Load right cell state
    movsd (%r13,%rbx), %xmm11   # rho_R
    movsd 8(%r13,%rbx), %xmm12  # u_R
    movsd 16(%r13,%rbx), %xmm13 # v_R
    movsd 24(%r13,%rbx), %xmm14 # w_R
    movsd 32(%r13,%rbx), %xmm15 # p_R
    
    # Clamp right cell density and pressure
    movsd -72(%rbp), %xmm0      # smalldens
    maxsd %xmm0, %xmm11
    movsd -80(%rbp), %xmm0      # smallpres
    maxsd %xmm0, %xmm15
    
    # Load gamma_R and e_R
    movsd 40(%r13,%rbx), %xmm0  # gamma_R
    movsd 48(%r13,%rbx), %xmm1  # e_R
    
    # Save right state to stack for later use
    movsd %xmm11, (%rsp)        # rho_R
    movsd %xmm12, 8(%rsp)       # u_R
    movsd %xmm13, 16(%rsp)      # v_R
    movsd %xmm14, 24(%rsp)      # w_R
    movsd %xmm15, 32(%rsp)      # p_R
    movsd %xmm0, 40(%rsp)       # gamma_R
    movsd %xmm1, 48(%rsp)       # e_R
    
    # Calculate flux array offset for this face
    mov %r9, %rcx
    mov $40, %rax
    imul %rax, %rcx             # 5 doubles * 8 bytes = 40 bytes per face
    
    # === Compute physical flux (simplified: use left state) ===
    
    # Mass flux = rho_L * u_L
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%r10,%rcx)
    
    # X-momentum flux = rho_L * u_L^2 + p_L
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0          # u_L^2
    mulsd %xmm4, %xmm0          # rho_L * u_L^2
    addsd %xmm8, %xmm0          # + p_L
    movsd %xmm0, 8(%r10,%rcx)
    
    # Y-momentum flux = rho_L * u_L * v_L
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 16(%r10,%rcx)
    
    # Z-momentum flux = rho_L * u_L * w_L
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%r10,%rcx)
    
    # Energy flux = (E_L + p_L) * u_L
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + e_L
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm0         # 0.5
    
    movsd %xmm5, %xmm1          # u_L
    mulsd %xmm1, %xmm1          # u_L^2
    movsd %xmm6, %xmm2          # v_L
    mulsd %xmm2, %xmm2          # v_L^2
    addsd %xmm2, %xmm1          # u_L^2 + v_L^2
    movsd %xmm7, %xmm2          # w_L
    mulsd %xmm2, %xmm2          # w_L^2
    addsd %xmm2, %xmm1          # u_L^2 + v_L^2 + w_L^2
    
    mulsd %xmm0, %xmm1          # 0.5 * (u_L^2 + v_L^2 + w_L^2)
    mulsd %xmm4, %xmm1          # rho_L * 0.5 * (...)
    addsd %xmm10, %xmm1         # + e_L = E_L
    
    movsd %xmm1, %xmm0
    addsd %xmm8, %xmm0          # E_L + p_L
    mulsd %xmm5, %xmm0          # (E_L + p_L) * u_L
    movsd %xmm0, 32(%r10,%rcx)
    
    # === Add viscosity (step 4) ===
    movsd -88(%rbp), %xmm0      # cvisc
    
    movsd %xmm5, %xmm1          # u_L
    subsd 8(%rsp), %xmm1        # u_L - u_R
    xorpd %xmm2, %xmm2          # 0.0 (fixed: was xorsd)
    maxsd %xmm2, %xmm1          # max(u_L - u_R, 0)
    mulsd %xmm0, %xmm1          # nu = cvisc * max(u_L - u_R, 0)
    
    # Add nu * (conserved_L - conserved_R)
    # Conserved mass
    movsd %xmm4, %xmm0
    subsd (%rsp), %xmm0         # rho_L - rho_R
    mulsd %xmm1, %xmm0
    movsd (%r10,%rcx), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r10,%rcx)
    
    # Conserved x-momentum
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0          # rho_L * u_L
    movsd (%rsp), %xmm2
    mulsd 8(%rsp), %xmm2        # rho_R * u_R
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 8(%r10,%rcx), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 8(%r10,%rcx)
    
    # Conserved y-momentum
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0          # rho_L * v_L
    movsd (%rsp), %xmm2
    mulsd 16(%rsp), %xmm2       # rho_R * v_R
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 16(%r10,%rcx), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 16(%r10,%rcx)
    
    # Conserved z-momentum
    movsd %xmm4, %xmm0
    mulsd %xmm7, %xmm0          # rho_L * w_L
    movsd (%rsp), %xmm2
    mulsd 24(%rsp), %xmm2       # rho_R * w_R
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 24(%r10,%rcx), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 24(%r10,%rcx)
    
    # Conserved energy
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm0         # 0.5
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + e_L
    movsd %xmm5, %xmm2
    mulsd %xmm2, %xmm2          # u_L^2
    movsd %xmm6, %xmm3
    mulsd %xmm3, %xmm3          # v_L^2
    addsd %xmm3, %xmm2
    movsd %xmm7, %xmm3
    mulsd %xmm3, %xmm3          # w_L^2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2          # 0.5 * (...)
    mulsd %xmm4, %xmm2          # rho_L * 0.5 * (...)
    addsd %xmm10, %xmm2         # E_L
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + e_R
    movsd 8(%rsp), %xmm3
    mulsd %xmm3, %xmm3          # u_R^2
    movsd 16(%rsp), %xmm4
    mulsd %xmm4, %xmm4          # v_R^2
    addsd %xmm4, %xmm3
    movsd 24(%rsp), %xmm4
    mulsd %xmm4, %xmm4          # w_R^2
    addsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3          # 0.5 * (...)
    movsd (%rsp), %xmm4
    mulsd %xmm4, %xmm3          # rho_R * 0.5 * (...)
    addsd 48(%rsp), %xmm3       # + e_R = E_R
    
    subsd %xmm3, %xmm2          # E_L - E_R
    mulsd %xmm1, %xmm2
    movsd 32(%r10,%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 32(%r10,%rcx)
    
    inc %r9
    jmp .face_loop
    
.face_loop_done:
    
    add $120, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

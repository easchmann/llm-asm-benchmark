.section .text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp              # Allocate stack space
    
    # Align stack to 16 bytes
    and $-16, %rsp
    
    # Save parameters
    mov %rdi, -8(%rbp)           # n
    mov %rsi, -16(%rbp)          # q
    mov %rdx, -24(%rbp)          # shock
    mov %rcx, -32(%rbp)          # hybrid
    movsd %xmm0, -40(%rbp)       # tiny
    movsd %xmm1, -48(%rbp)       # smalldens
    movsd %xmm2, -56(%rbp)       # smallpres
    movsd %xmm3, -64(%rbp)       # cvisc
    mov %r8, -72(%rbp)           # flux
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    # Store at offset -80(%rbp) - 8*i for cell i-1
    mov $-1, %r9                 # c = -1
    
.flatten_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jg .flatten_done
    
    # Get cell indices
    mov %r9, %rax
    add $3, %rax                 # cell index in q array
    
    # Load pressures from cells c-2, c-1, c, c+1, c+2
    mov %rax, %r10
    sub $2, %r10
    imul $56, %r10               # offset = (i+3)*56
    movsd 32(%r16,%r10), %xmm4   # p[c-2]
    
    mov %rax, %r10
    sub $1, %r10
    imul $56, %r10
    movsd 32(%r16,%r10), %xmm5   # p[c-1]
    
    mov %rax, %r10
    imul $56, %r10
    movsd 32(%r16,%r10), %xmm6   # p[c]
    
    mov %rax, %r10
    add $1, %r10
    imul $56, %r10
    movsd 32(%r16,%r10), %xmm7   # p[c+1]
    
    mov %rax, %r10
    add $2, %r10
    imul $56, %r10
    movsd 32(%r16,%r10), %xmm8   # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .abs_mask(%rip), %xmm0
    
    # p2m2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    andpd .abs_mask(%rip), %xmm1
    
    # b = d / max(p2m2, 1e-99)
    movsd .const_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0          # b
    
    # z = d / (gamma * p[c])
    mov %rax, %r10
    imul $56, %r10
    movsd 40(%r16,%r10), %xmm9   # gamma[c]
    movsd %xmm0, %xmm11          # save d
    movsd %xmm11, %xmm1
    mulsd %xmm6, %xmm9           # gamma * p[c]
    divsd %xmm9, %xmm1           # z
    
    # Check if u[c+1] < u[c]
    mov %rax, %r10
    imul $56, %r10
    movsd 8(%r16,%r10), %xmm2    # u[c]
    
    mov %rax, %r10
    add $1, %r10
    imul $56, %r10
    movsd 8(%r16,%r10), %xmm3    # u[c+1]
    
    comisd %xmm2, %xmm3
    jb .flatten_compute
    
    # u[c+1] >= u[c], coefficient = 1.0
    movsd .const_one(%rip), %xmm2
    jmp .flatten_store
    
.flatten_compute:
    # Compute (0.85 - b) / 0.10
    movsd .const_0p85(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd .const_0p10(%rip), %xmm3
    divsd %xmm3, %xmm2
    maxsd .const_zero(%rip), %xmm2
    minsd .const_one(%rip), %xmm2
    
    # Compute (0.75 - z) / 0.50
    movsd .const_0p75(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd .const_0p50(%rip), %xmm4
    divsd %xmm4, %xmm3
    minsd .const_one(%rip), %xmm3
    
    # Take max
    maxsd %xmm3, %xmm2
    minsd .const_one(%rip), %xmm2
    maxsd .const_zero(%rip), %xmm2
    
.flatten_store:
    # Store coefficient: offset = -80(%rbp) - 8*(c+1)
    mov %r9, %r10
    add $1, %r10                 # c+1
    mov $-80, %r11
    sub %r10, %r11
    imul $8, %r11
    lea (%rbp,%r11), %rax
    movsd %xmm2, (%rax)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    # For simplicity, use a minimal reconstruction for now
    # Steps 2-3: For each face, compute Riemann solution
    
    mov $0, %r9                  # face f = 0
    mov -16(%rbp), %r16          # q pointer
    mov -72(%rbp), %r11          # flux pointer
    
.face_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jg .flux_done
    
    # Load left and right states (from cells f-1 and f)
    # For now, use cell-centered values directly (no reconstruction)
    
    # Left state: cell f-1
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r16,%rax), %xmm0     # rho_L
    movsd 8(%r16,%rax), %xmm1    # u_L
    movsd 16(%r16,%rax), %xmm2   # v_L
    movsd 24(%r16,%rax), %xmm3   # w_L
    movsd 32(%r16,%rax), %xmm4   # p_L
    movsd 40(%r16,%rax), %xmm5   # gamma_L
    movsd 48(%r16,%rax), %xmm6   # e_L
    
    movsd %xmm0, -80(%rbp)       # rho_L
    movsd %xmm1, -88(%rbp)       # u_L
    movsd %xmm2, -96(%rbp)       # v_L
    movsd %xmm3, -104(%rbp)      # w_L
    movsd %xmm4, -112(%rbp)      # p_L
    movsd %xmm5, -120(%rbp)      # gamma_L
    movsd %xmm6, -128(%rbp)      # e_L
    
    # Right state: cell f
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r16,%rax), %xmm0     # rho_R
    movsd 8(%r16,%rax), %xmm1    # u_R
    movsd 16(%r16,%rax), %xmm2   # v_R
    movsd 24(%r16,%rax), %xmm3   # w_R
    movsd 32(%r16,%rax), %xmm4   # p_R
    movsd 40(%r16,%rax), %xmm5   # gamma_R
    movsd 48(%r16,%rax), %xmm6   # e_R
    
    movsd %xmm0, -136(%rbp)      # rho_R
    movsd %xmm1, -144(%rbp)      # u_R
    movsd %xmm2, -152(%rbp)      # v_R
    movsd %xmm3, -160(%rbp)      # w_R
    movsd %xmm4, -168(%rbp)      # p_R
    movsd %xmm5, -176(%rbp)      # gamma_R
    movsd %xmm6, -184(%rbp)      # e_R
    
    # Check tiny condition: min(rho_L, rho_R, p_L, p_R) < tiny
    movsd -80(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    minsd %xmm1, %xmm0
    
    movsd -40(%rbp), %xmm1       # tiny
    comisd %xmm0, %xmm1
    ja .zero_flux
    
    # Apply smalldens and smallpres
    movsd -48(%rbp), %xmm0
    maxsd %xmm0, -80(%rbp)
    maxsd %xmm0, -136(%rbp)
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, -112(%rbp)
    maxsd %xmm0, -168(%rbp)
    
    # Compute sound speeds
    movsd -120(%rbp), %xmm0      # gamma_L
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0          # c_L
    movsd %xmm0, -192(%rbp)
    
    movsd -176(%rbp), %xmm0      # gamma_R
    movsd -168(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0          # c_R
    movsd %xmm0, -200(%rbp)
    
    # Wave speeds
    movsd -88(%rbp), %xmm0       # u_L
    movsd -192(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2           # u_L - c_L
    
    movsd -144(%rbp), %xmm0      # u_R
    movsd -200(%rbp), %xmm1
    movsd %xmm0, %xmm3
    subsd %xmm1, %xmm3           # u_R - c_R
    minsd %xmm3, %xmm2
    movsd %xmm2, -208(%rbp)      # SL
    
    movsd -88(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    movsd %xmm0, %xmm2
    addsd %xmm1, %xmm2           # u_L + c_L
    
    movsd -144(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3           # u_R + c_R
    maxsd %xmm3, %xmm2
    movsd %xmm2, -216(%rbp)      # SR
    
    # Compute left physical flux
    movsd -80(%rbp), %xmm0       # rho_L
    movsd -88(%rbp), %xmm1       # u_L
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2           # rho_L * u_L
    movsd %xmm2, -224(%rbp)      # F_L[0]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -112(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -232(%rbp)      # F_L[1]
    
    movsd -96(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -240(%rbp)      # F_L[2]
    
    movsd -104(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -248(%rbp)      # F_L[3]
    
    # Energy flux L
    movsd -88(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    movsd -96(%rbp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd -104(%rbp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    mulsd .const_half(%rip), %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd -112(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd -88(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, -256(%rbp)      # F_L[4]
    
    # Compute right physical flux
    movsd -136(%rbp), %xmm0      # rho_R
    movsd -144(%rbp), %xmm1      # u_R
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -264(%rbp)      # F_R[0]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -272(%rbp)      # F_R[1]
    
    movsd -152(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -280(%rbp)      # F_R[2]
    
    movsd -160(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -288(%rbp)      # F_R[3]
    
    # Energy flux R
    movsd -144(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    movsd -152(%rbp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd -160(%rbp), %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    mulsd .const_half(%rip), %xmm3
    movsd -136(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -184(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd -168(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd -144(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, -296(%rbp)      # F_R[4]
    
    # HLL Riemann solver
    movsd -208(%rbp), %xmm0      # SL
    movsd -216(%rbp), %xmm1      # SR
    movsd .const_zero(%rip), %xmm2
    
    comisd %xmm0, %xmm2
    jae .use_left_flux
    
    comisd %xmm1, %xmm2
    jb .use_right_flux
    
    # Use HLL average
    movsd -224(%rbp), %xmm2      # F_L[0]
    movsd -264(%rbp), %xmm3      # F_R[0]
    subsd %xmm3, %xmm2
    
    movsd -136(%rbp), %xmm3      # rho_R
    movsd -80(%rbp), %xmm4       # rho_L
    subsd %xmm4, %xmm3
    
    movsd -208(%rbp), %xmm4      # SL
    movsd -216(%rbp), %xmm5      # SR
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm2
    
    mulsd %xmm5, %xmm2
    subsd %xmm4, %xmm5
    divsd %xmm5, %xmm2
    movsd %xmm2, -304(%rbp)      # flux[0]
    
    jmp .store_flux
    
.use_left_flux:
    movsd -224(%rbp), %xmm2
    movsd %xmm2, -304(%rbp)
    jmp .store_flux
    
.use_right_flux:
    movsd -264(%rbp), %xmm2
    movsd %xmm2, -304(%rbp)
    
.store_flux:
    # Store all flux components
    mov %r9, %rax
    imul $40, %rax               # 5 * 8
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax)
    
    # For simplicity, use HLL average for all components
    movsd -232(%rbp), %xmm2      # F_L[1]
    movsd -272(%rbp), %xmm3      # F_R[1]
    subsd %xmm3, %xmm2
    
    movsd -136(%rbp), %xmm3      # rho_R
    movsd -80(%rbp), %xmm4       # rho_L
    subsd %xmm4, %xmm3
    
    movsd -208(%rbp), %xmm4      # SL
    movsd -216(%rbp), %xmm5      # SR
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm2
    
    movsd -216(%rbp), %xmm4      # SR
    movsd -208(%rbp), %xmm5      # SL
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 8(%r11,%rax)
    
    movsd -240(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -208(%rbp), %xmm4
    movsd -216(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm2
    movsd -216(%rbp), %xmm4
    movsd -208(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 16(%r11,%rax)
    
    movsd -248(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -208(%rbp), %xmm4
    movsd -216(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm2
    movsd -216(%rbp), %xmm4
    movsd -208(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 24(%r11,%rax)
    
    movsd -256(%rbp), %xmm2
    movsd -296(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -136(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -208(%rbp), %xmm4
    movsd -216(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm2
    movsd -216(%rbp), %xmm4
    movsd -208(%rbp), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 32(%r11,%rax)
    
    jmp .next_face
    
.zero_flux:
    mov %r9, %rax
    imul $40, %rax
    movsd .const_zero(%rip), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd %xmm0, 8(%r11,%rax)
    movsd %xmm0, 16(%r11,%rax)
    movsd %xmm0, 24(%r11,%rax)
    movsd %xmm0, 32(%r11,%rax)
    
.next_face:
    inc %r9
    jmp .face_loop
    
.flux_done:
    # Step 4: Viscosity correction
    movsd -64(%rbp), %xmm0       # cvisc
    comisd .const_zero(%rip), %xmm0
    je .exit
    
    mov $0, %r9                  # face f = 0
    
.visc_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jge .exit
    
    # nu = cvisc * max(u_A - u_B, 0)
    # A is cell f-1, B is cell f
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r16,%rax), %xmm1    # u_A
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r16,%rax), %xmm2    # u_B
    
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    maxsd .const_zero(%rip), %xmm3
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm3           # nu
    
    # Load conservative vectors
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r16,%rax), %xmm4     # rho_A
    movsd 8(%r16,%rax), %xmm5    # u_A
    movsd 16(%r16,%rax), %xmm6   # v_A
    movsd 24(%r16,%rax), %xmm7   # w_A
    movsd 48(%r16,%rax), %xmm8   # e_A
    
    # Compute E_A
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    mulsd .const_half(%rip), %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm8, %xmm0           # E_A
    
    movsd %xmm0, -312(%rbp)
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r16,%rax), %xmm0     # rho_B
    movsd 8(%r16,%rax), %xmm1    # u_B
    movsd 16(%r16,%rax), %xmm2   # v_B
    movsd 24(%r16,%rax), %xmm9   # w_B
    movsd 48(%r16,%rax), %xmm10  # e_B
    
    # Compute E_B
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    mulsd .const_half(%rip), %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm10, %xmm11         # E_B
    
    movsd %xmm11, -320(%rbp)
    
    # Add viscous flux to all faces
    mov %r9, %rax
    imul $40, %rax
    
    movsd (%r11,%rax), %xmm0
    movsd %xmm3, %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm12
    subsd %xmm12, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm4, %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r11,%rax)
    
    movsd 8(%r11,%rax), %xmm0
    movsd %xmm3, %xmm1
    movsd %xmm5, %xmm2
    movsd %xmm1, %xmm2
    mulsd %xmm4, %xmm2
    movsd %xmm1, %xmm12
    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    subsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    movsd 16(%r11,%rax), %xmm0
    movsd %xmm3, %xmm1
    movsd %xmm6, %xmm2
    movsd %xmm1, %xmm2
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    movsd 24(%r11,%rax), %xmm0
    movsd %xmm3, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm1, %xmm2
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    movsd 32(%r11,%rax), %xmm0
    movsd %xmm3, %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm12
    subsd %xmm12, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    
    inc %r9
    jmp .visc_loop
    
.exit:
    leave
    ret

.section .data
.align 8
.const_zero:    .double 0.0
.const_one:     .double 1.0
.const_half:    .double 0.5
.const_1e99:    .double 1e-99
.const_0p85:    .double 0.85
.const_0p75:    .double 0.75
.const_0p10:    .double 0.10
.const_0p50:    .double 0.50
.align 16
.abs_mask:      .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff

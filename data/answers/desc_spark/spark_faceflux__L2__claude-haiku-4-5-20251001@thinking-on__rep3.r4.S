.section .rodata
.align 8
const_one: .double 1.0
const_zero: .double 0.0
const_half: .double 0.5
const_1_3: .double 0.33333333333333333
const_2_3: .double 0.66666666666666667
const_neg_1_6: .double -0.16666666666666667
const_1_6: .double 0.16666666666666667
const_5_6: .double 0.83333333333333333
const_neg_7_6: .double -1.16666666666666667
const_11_6: .double 1.83333333333333333
const_13_12: .double 1.08333333333333333
const_1_4: .double 0.25
const_1e_36: .double 1.0e-36
const_1e_99: .double 1.0e-99
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_0_75: .double 0.75
const_0_85: .double 0.85
const_0_25: .double 0.25
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0

.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $16384, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # 9th arg (flux) at [rbp+16]
    
    mov %rdi, %r14              # r14 = n
    mov %rsi, %r13              # r13 = q pointer
    mov %rdx, %r12              # r12 = shock pointer
    mov %rcx, %r15              # r15 = hybrid
    mov 16(%rbp), %r11          # r11 = flux pointer
    
    # Save floating-point arguments in local stack area
    mov %rsp, %rbx              # rbx = local storage base
    movsd %xmm0, 0(%rbx)        # tiny at offset 0
    movsd %xmm1, 8(%rbx)        # smalldens at offset 8
    movsd %xmm2, 16(%rbx)       # smallpres at offset 16
    movsd %xmm3, 24(%rbx)       # cvisc at offset 24
    
    # Local storage layout (starting at rbx):
    # 0: tiny
    # 8: smalldens
    # 16: smallpres
    # 24: cvisc
    # 32: reconstruction workspace (f*120 bytes per cell for -1 to n)
    
    mov $32, %r8                # workspace offset
    
    # === PHASE 1: FLATTENING ===
    # For cells C = -1 to n, compute flattening factors
    mov $-1, %r10d              # r10d = C
    
.flatten_loop:
    cmp %r14d, %r10d
    jg .flatten_done
    
    # For now, set f_C = 1.0 (no flattening)
    movsd const_one(%rip), %xmm0
    mov %r10d, %eax
    add $1, %eax                # index = C + 1 (offset from -1)
    imul $8, %eax
    add %r8, %rax               # absolute offset in local storage
    movsd %xmm0, (%rbx,%rax)
    
    inc %r10d
    jmp .flatten_loop
    
.flatten_done:
    
    # === PHASE 2: RECONSTRUCTION ===
    # For cells C = -1 to n, compute q+_C and q-_C for all 7 variables
    
    mov $(32 + 1024), %r8       # reconstruction workspace offset
    mov $-1, %r10d              # r10d = C
    
.recon_loop:
    cmp %r14d, %r10d
    jg .recon_done
    
    # For each variable v = 0..6
    xor %r9d, %r9d              # r9d = v
    
.recon_var_loop:
    cmp $7, %r9d
    jge .recon_next_cell
    
    # Compute variable offset: v * 8
    mov %r9, %r11
    imul $8, %r11
    
    # Load stencil from q array: cells C-2, C-1, C, C+1, C+2
    # Cell index in q array is (cell_index + 4) since q holds cells -4 to n+3
    # Each cell has 7 doubles (56 bytes)
    
    # Cell C-2
    mov %r10, %rax
    sub $2, %rax                # C - 2
    add $4, %rax                # (C-2) + 4
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax), %xmm0    # q_{C-2}
    
    # Cell C-1
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax), %xmm1    # q_{C-1}
    
    # Cell C
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax), %xmm2    # q_C
    
    # Cell C+1
    mov %r10, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax), %xmm3    # q_{C+1}
    
    # Cell C+2
    mov %r10, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax), %xmm4    # q_{C+2}
    
    # Compute P1, P2, P3 (right-biased)
    # P1 = (1/3)*q_{-2} - (7/6)*q_{-1} + (11/6)*q_0
    movsd %xmm0, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_neg_7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5          # xmm5 = P1
    
    # P2 = -(1/6)*q_{-1} + (5/6)*q_0 + (1/3)*q_{+1}
    movsd %xmm1, %xmm6
    mulsd const_neg_1_6(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd const_5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd const_1_3(%rip), %xmm7
    addsd %xmm7, %xmm6          # xmm6 = P2
    
    # P3 = (1/3)*q_0 + (5/6)*q_{+1} - (1/6)*q_{+2}
    movsd %xmm2, %xmm7
    mulsd const_1_3(%rip), %xmm7
    movsd %xmm3, %xmm9
    mulsd const_5_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd const_neg_1_6(%rip), %xmm9
    addsd %xmm9, %xmm7          # xmm7 = P3
    
    # For simplified version, use uniform weights
    # q+_C = (P1 + P2 + P3) / 3
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    mulsd const_1_3(%rip), %xmm8  # xmm8 = q+_C
    
    # Similarly compute M1, M2, M3 (left-biased)
    # M1 = -(1/6)*q_{-2} + (5/6)*q_{-1} + (1/3)*q_0
    movsd %xmm0, %xmm9
    mulsd const_neg_1_6(%rip), %xmm9
    movsd %xmm1, %xmm10
    mulsd const_5_6(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd const_1_3(%rip), %xmm10
    addsd %xmm10, %xmm9         # xmm9 = M1
    
    # M2 = (1/3)*q_{-1} + (5/6)*q_0 - (1/6)*q_{+1}
    movsd %xmm1, %xmm10
    mulsd const_1_3(%rip), %xmm10
    movsd %xmm2, %xmm11
    mulsd const_5_6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd const_neg_1_6(%rip), %xmm11
    addsd %xmm11, %xmm10        # xmm10 = M2
    
    # M3 = (11/6)*q_0 - (7/6)*q_{+1} + (1/3)*q_{+2}
    movsd %xmm2, %xmm11
    mulsd const_11_6(%rip), %xmm11
    movsd %xmm3, %xmm12
    mulsd const_neg_7_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm4, %xmm12
    mulsd const_1_3(%rip), %xmm12
    addsd %xmm12, %xmm11        # xmm11 = M3
    
    # q-_C = (M1 + M2 + M3) / 3
    movsd %xmm9, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm11, %xmm12
    mulsd const_1_3(%rip), %xmm12  # xmm12 = q-_C
    
    # Store q+ and q-
    mov %r10, %rax
    add $1, %rax                # offset from -1
    imul $112, %rax             # 7 vars * 8 bytes * 2 (+ and -)
    add %r8, %rax
    
    mov %r9, %rdx
    shl $3, %rdx
    
    add %rdx, %rax
    movsd %xmm8, (%rbx,%rax)    # q+_C
    
    mov %r10, %rcx
    add $1, %rcx
    imul $112, %rcx
    add %r8, %rcx
    mov %r9, %rdx
    shl $3, %rdx
    add %rdx, %rcx
    add $56, %rcx
    movsd %xmm12, (%rbx,%rcx)   # q-_C
    
    inc %r9d
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r10d
    jmp .recon_loop
    
.recon_done:
    
    # === PHASE 3: FACE FLUX COMPUTATION ===
    # Loop over faces f = 0 to n
    xor %r10d, %r10d            # r10d = f
    
.flux_loop:
    cmp %r14d, %r10d
    jg .flux_done
    
    # Face f is between cells f-1 (A) and f (B)
    # Get left state from cell f-1, right state from cell f
    
    # For now, initialize flux to simple Lax-Friedrichs form
    mov %r10d, %eax
    imul $40, %eax              # offset = f * 5 * 8 (5 components * 8 bytes)
    lea (%r11,%rax), %rcx       # rcx = address of flux[5*f]
    
    # Get cell A (f-1) and cell B (f) indices in q array
    mov %r10d, %eax
    sub $1, %eax                # A = f - 1
    add $4, %eax                # offset for guard cells
    imul $56, %eax
    mov %rax, %r8               # r8 = offset to cell A
    
    mov %r10d, %eax
    add $4, %eax                # B = f (already at position f)
    imul $56, %eax
    mov %rax, %r9               # r9 = offset to cell B
    
    # Extract densities
    movsd (%r13,%r8), %xmm0     # rho_A
    movsd (%r13,%r9), %xmm1     # rho_B
    
    # Extract x-velocities (offset 8 bytes from cell start)
    movsd 8(%r13,%r8), %xmm2    # u_A
    movsd 8(%r13,%r9), %xmm3    # u_B
    
    # For simplified flux: compute mass flux from Lax-Friedrichs
    # F_mass = (rho_A * u_A + rho_B * u_B) / 2
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4          # rho_A * u_A
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5          # rho_B * u_B
    addsd %xmm4, %xmm5
    mulsd const_half(%rip), %xmm5  # average
    
    movsd %xmm5, (%rcx)         # flux mass component
    
    # x-momentum flux: (rho_A*u_A*u_A + p_A + rho_B*u_B*u_B + p_B) / 2
    movsd 32(%r13,%r8), %xmm6   # p_A (offset 32 = 4*8)
    movsd 32(%r13,%r9), %xmm7   # p_B
    
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8          # rho_A * u_A^2
    addsd %xmm6, %xmm8
    
    movsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9          # rho_B * u_B^2
    addsd %xmm7, %xmm9
    
    addsd %xmm8, %xmm9
    mulsd const_half(%rip), %xmm9
    
    movsd %xmm9, 8(%rcx)        # flux x-momentum component
    
    # y-momentum flux: (rho_A*u_A*v_A + rho_B*u_B*v_B) / 2
    movsd 16(%r13,%r8), %xmm8   # v_A
    movsd 16(%r13,%r9), %xmm9   # v_B
    
    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10         # rho_A * u_A * v_A
    
    movsd %xmm1, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm9, %xmm11         # rho_B * u_B * v_B
    
    addsd %xmm10, %xmm11
    mulsd const_half(%rip), %xmm11
    
    movsd %xmm11, 16(%rcx)      # flux y-momentum component
    
    # z-momentum flux: (rho_A*u_A*w_A + rho_B*u_B*w_B) / 2
    movsd 24(%r13,%r8), %xmm8   # w_A
    movsd 24(%r13,%r9), %xmm9   # w_B
    
    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10         # rho_A * u_A * w_A
    
    movsd %xmm1, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm9, %xmm11         # rho_B * u_B * w_B
    
    addsd %xmm10, %xmm11
    mulsd const_half(%rip), %xmm11
    
    movsd %xmm11, 24(%rcx)      # flux z-momentum component
    
    # Energy flux: compute E_s and multiply by u_s
    movsd 48(%r13,%r8), %xmm8   # eps_A
    movsd 48(%r13,%r9), %xmm9   # eps_B
    
    # E_A = 0.5 * rho_A * (u_A^2 + v_A^2 + w_A^2) + eps_A
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10         # u_A^2
    movsd 16(%r13,%r8), %xmm11
    mulsd %xmm11, %xmm11        # v_A^2
    addsd %xmm11, %xmm10
    movsd 24(%r13,%r8), %xmm11
    mulsd %xmm11, %xmm11        # w_A^2
    addsd %xmm11, %xmm10
    mulsd const_half(%rip), %xmm10
    mulsd %xmm0, %xmm10
    addsd %xmm8, %xmm10         # E_A
    
    # E_B similar
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11         # u_B^2
    movsd 16(%r13,%r9), %xmm12
    mulsd %xmm12, %xmm12        # v_B^2
    addsd %xmm12, %xmm11
    movsd 24(%r13,%r9), %xmm12
    mulsd %xmm12, %xmm12        # w_B^2
    addsd %xmm12, %xmm11
    mulsd const_half(%rip), %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm9, %xmm11         # E_B
    
    # Energy flux = (E_A * u_A + E_B * u_B) / 2
    movsd %xmm10, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm11, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm8, %xmm9
    mulsd const_half(%rip), %xmm9
    
    movsd %xmm9, 32(%rcx)       # flux energy component
    
    inc %r10d
    jmp .flux_loop
    
.flux_done:
    
    add $16384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

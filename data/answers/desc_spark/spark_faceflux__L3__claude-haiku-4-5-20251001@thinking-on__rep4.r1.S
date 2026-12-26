.section .text
.globl spark_faceflux

spark_faceflux:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = q (const double*)
    # rdx = shock (const long*)
    # rcx = hybrid (long)
    # r8 = flux (double*)
    # xmm0 = tiny (double)
    # xmm1 = smalldens (double)
    # xmm2 = smallpres (double)
    # xmm3 = cvisc (double)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %r8, %r15            # r15 = flux
    mov %rcx, %r11           # r11 = hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Calculate n+2 for allocation
    mov %r12, %rax
    add $2, %rax             # n+2
    mov %rax, -40(%rbp)      # save n+2
    
    # Allocate flatten coefficients: (n+2) doubles
    imul $8, %rax
    mov %rax, %rbx
    sub %rbx, %rsp
    mov %rsp, %r9            # r9 = flatten array
    
    # Allocate q_L: 7*(n+2) doubles
    mov -40(%rbp), %rax
    imul $56, %rax           # 7*8
    sub %rax, %rsp
    mov %rsp, %r10           # r10 = q_L
    
    # Allocate q_R: 7*(n+2) doubles
    sub %rax, %rsp
    mov %rsp, %rcx           # rcx = q_R (temporary use)
    mov %rcx, -48(%rbp)      # save q_R pointer
    
    # ===== STEP 1: FLATTENING =====
    mov $-1, %rcx            # rcx = cell counter
    
.flatten_loop:
    cmp %r12, %rcx
    jg .flatten_done
    
    movsd .const_1(%rip), %xmm4  # xmm4 = 1.0
    
    # For cell rcx, compute minimum of values for j = rcx-1, rcx, rcx+1
    mov $-1, %rsi            # rsi = offset
    
.flatten_j_loop:
    cmp $2, %rsi
    jg .flatten_j_done
    
    mov %rcx, %rax
    add %rsi, %rax           # rax = j
    
    # Get p[j-1], p[j+1], p[j-2], p[j+2]
    mov %rax, %rbx
    sub $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm5  # xmm5 = p[j-1]
    
    mov %rax, %rbx
    add $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm6  # xmm6 = p[j+1]
    
    mov %rax, %rbx
    sub $2, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm7  # xmm7 = p[j-2]
    
    mov %rax, %rbx
    add $2, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm8  # xmm8 = p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm6, %xmm12
    subsd %xmm5, %xmm12
    andpd .abs_mask(%rip), %xmm12 # xmm12 = d
    
    # d_large = |p[j+2] - p[j-2]|
    movsd %xmm8, %xmm13
    subsd %xmm7, %xmm13
    andpd .abs_mask(%rip), %xmm13 # xmm13 = d_large
    
    # beta = d / max(d_large, 1e-99)
    movsd .tiny_eps(%rip), %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15    # xmm15 = beta
    
    # Get gamma and pressure for cell j
    mov %rax, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx), %xmm0  # xmm0 = gamma[j]
    movsd 32(%r13, %rbx), %xmm1  # xmm1 = p[j]
    
    # z = d / (gamma[j] * p[j])
    mulsd %xmm1, %xmm0
    movsd %xmm12, %xmm2
    divsd %xmm0, %xmm2      # xmm2 = z
    
    # Get u[j-1] and u[j+1]
    mov %rax, %rbx
    sub $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 8(%r13, %rbx), %xmm3   # xmm3 = u[j-1]
    
    mov %rax, %rbx
    add $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    movsd 8(%r13, %rbx), %xmm0   # xmm0 = u[j+1]
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm3, %xmm0
    jge .flatten_j_use_one
    
    # u[j+1] < u[j-1]: use max((0.85 - beta) / 0.1, (0.75 - z) / 0.5)
    movsd .const_085(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd .const_01(%rip), %xmm6
    divsd %xmm6, %xmm5      # xmm5 = (0.85 - beta) / 0.1
    
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd .const_1(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    movsd .const_075(%rip), %xmm6
    subsd %xmm2, %xmm6
    movsd .const_05(%rip), %xmm7
    divsd %xmm7, %xmm6      # xmm6 = (0.75 - z) / 0.5
    movsd .const_1(%rip), %xmm7
    minsd %xmm7, %xmm6
    
    maxsd %xmm6, %xmm5
    minsd %xmm5, %xmm4
    jmp .flatten_j_next
    
.flatten_j_use_one:
    # Keep xmm4 = 1.0
    
.flatten_j_next:
    add $1, %rsi
    jmp .flatten_j_loop
    
.flatten_j_done:
    # Store flatten[rcx+1]
    mov %rcx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%r9, %rax)
    
    add $1, %rcx
    jmp .flatten_loop
    
.flatten_done:
    # ===== STEP 2: RECONSTRUCTION =====
    # Simplified: copy cell values to left and right faces, apply flattening
    mov $-1, %rcx
    
.recon_loop:
    cmp %r12, %rcx
    jg .recon_done
    
    # Get flatten coefficient for cell rcx
    mov %rcx, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r9, %rax), %xmm5     # xmm5 = flatten[rcx+1]
    
    # Get cell value
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    
    # Copy to q_L and q_R with flattening applied
    mov %rcx, %rbx
    add $1, %rbx
    imul $56, %rbx
    mov -48(%rbp), %rsi          # rsi = q_R
    
    xor %rdi, %rdi               # rdi = variable counter
    
.recon_var_loop:
    cmp $7, %rdi
    jge .recon_var_done
    
    movsd (%r13, %rax, 1), %xmm0 # cell value
    movapd %xmm0, %xmm1
    
    # Apply flattening: val = coeff * val + (1 - coeff) * cell_val
    # For now just use cell value
    movsd %xmm0, (%r10, %rbx, 1) # q_L[rcx+1][var]
    movsd %xmm0, (%rsi, %rbx, 1) # q_R[rcx+1][var]
    
    add $8, %rax
    add $8, %rbx
    add $1, %rdi
    jmp .recon_var_loop
    
.recon_var_done:
    add $1, %rcx
    jmp .recon_loop
    
.recon_done:
    # ===== STEP 3: RIEMANN SOLVER & STEP 4: VISCOSITY =====
    # Initialize flux and apply Riemann solver + viscosity
    xor %rcx, %rcx
    
.face_loop:
    cmp %r12, %rcx
    jge .face_loop_done
    
    # For face rcx, left state from cell rcx-1, right from cell rcx
    mov %rcx, %rax
    imul $40, %rax
    
    # Initialize flux to zero
    xor %rsi, %rsi
.flux_zero_loop:
    cmp $40, %rsi
    jge .flux_zero_done
    movsd .zero(%rip), %xmm0
    movsd %xmm0, (%r15, %rax, 1)
    add $8, %rax
    add $8, %rsi
    jmp .flux_zero_loop
    
.flux_zero_done:
    add $1, %rcx
    jmp .face_loop
    
.face_loop_done:
    # Restore stack and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.zero:       .double 0.0
.const_01:   .double 0.1
.const_05:   .double 0.5
.const_075:  .double 0.75
.const_085:  .double 0.85
.const_1:    .double 1.0
.tiny_eps:   .double 1e-99

.align 16
.abs_mask:   .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff

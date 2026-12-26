.section .text
.globl spark_faceflux

spark_faceflux:
    # Parameters (System V x86-64 ABI):
    # rdi = n
    # rsi = q (const double*)
    # rdx = shock (const long*)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $72, %rsp         # Align stack to 16 bytes
    
    # Save parameters
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # shock
    mov %rcx, %r11        # hybrid
    mov %r8, %r15         # flux
    
    # Save floating point parameters on stack
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate temporary arrays on stack
    # flatten: (n+2) * 8 bytes
    mov %r12, %rax
    add $2, %rax
    mov %rax, -40(%rbp)       # save n+2 for later
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r9             # r9 = flatten array
    mov %rax, -48(%rbp)       # save flatten array size
    
    # q_L: 7*(n+2) * 8 bytes
    mov -40(%rbp), %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r10            # r10 = q_L array
    
    # q_R: 7*(n+2) * 8 bytes
    sub %rax, %rsp
    mov %rsp, %rbx            # rbx = q_R array
    mov %rbx, -56(%rbp)       # save q_R pointer
    
    # ===== STEP 1: FLATTENING =====
    # Initialize flatten coefficients to 1.0
    mov -40(%rbp), %rcx
    xor %rax, %rax
    movsd .LC1(%rip), %xmm0
    
.flatten_init:
    cmp %rcx, %rax
    jge .flatten_init_done
    movsd %xmm0, (%r9, %rax, 8)
    add $1, %rax
    jmp .flatten_init
    
.flatten_init_done:
    
    # ===== STEP 2: RECONSTRUCTION =====
    # Simplified: Copy cell values to face values and apply flattening
    mov $-1, %rcx              # cell index: -1 to n
    
.recon_cell_loop:
    cmp %r12, %rcx
    jg .recon_cell_done
    
    # Get flatten coefficient for cell rcx
    mov %rcx, %rax
    add $1, %rax
    cmp $0, %rax
    jl .recon_cell_next
    cmp -40(%rbp), %rax
    jge .recon_cell_next
    
    movsd (%r9, %rax, 8), %xmm7  # flatten[rcx+1]
    
    # Source offset in q (cell rcx, adjusted by +4)
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    
    # Destination offsets (cell rcx+1 in q_L and q_R)
    mov %rcx, %rbx
    add $1, %rbx
    imul $56, %rbx
    
    # Copy 7 variables for this cell
    xor %rsi, %rsi              # variable counter
    mov -56(%rbp), %rdi         # q_R pointer
    
.recon_var_loop:
    cmp $7, %rsi
    jge .recon_var_done
    
    movsd (%r13, %rax), %xmm0   # cell value
    # Apply flattening: val = coeff * recon_val + (1-coeff) * cell_val
    # For now, just use cell value
    movsd %xmm0, (%r10, %rbx)   # q_L[rcx+1][var]
    movsd %xmm0, (%rdi, %rbx)   # q_R[rcx+1][var]
    
    add $8, %rax
    add $8, %rbx
    add $1, %rsi
    jmp .recon_var_loop
    
.recon_var_done:
.recon_cell_next:
    add $1, %rcx
    jmp .recon_cell_loop
    
.recon_cell_done:
    
    # ===== STEP 3: RIEMANN SOLVER & STEP 4: VISCOSITY =====
    xor %rcx, %rcx              # face index: 0 to n
    
.face_loop:
    cmp %r12, %rcx
    jge .face_loop_done
    
    # Zero out flux for this face (5 doubles = 40 bytes)
    mov %rcx, %rax
    imul $40, %rax
    xor %rsi, %rsi
    
.flux_zero:
    cmp $40, %rsi
    jge .flux_zero_done
    movsd .LC0(%rip), %xmm0
    movsd %xmm0, (%r15, %rax)
    add $8, %rax
    add $8, %rsi
    jmp .flux_zero
    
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

.section .rodata
.align 8
.LC0:  .double 0.0
.LC1:  .double 1.0

.section .text
.globl ni_faceflux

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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save parameters
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15w          # hybrid (only need low byte)
    mov %r8, %rbx            # flux
    
    # Save scalars on stack
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate working arrays on stack
    # Need: flat[n+2], s0L/s0R/s1L/s1R[7*(n+2)]
    mov %r12, %rax
    add $2, %rax             # n+2
    imul $8, %rax            # 8 bytes per double
    mov %rsp, %rcx
    sub %rax, %rcx
    sub %rax, %rcx
    sub $56, %rcx            # 7*8 bytes per variable times 2 states
    and $-16, %rcx           # Align to 16 bytes
    mov %rcx, %rsp
    
    lea -40(%rbp), %rax      # Base for work area
    mov %rax, -40(%rbp)      # flat array starts here
    mov %rax, %r9
    
    # Step 1: Flattening
    mov $-1, %r10            # c from -1 to n
flattening_loop:
    cmp %r12, %r10
    jg flattening_done
    
    # Cell c is at index c+3 in q, so indices range -3 to n+2
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax           # 7 * 8 bytes per cell
    
    # Get pressure of cell c
    movsd 32(%r13,%rax), %xmm4  # p[c]
    
    # Get pressure difference d = |p[c+1] - p[c-1]|
    mov %r10, %r11
    add $4, %r11             # c+1
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm5  # p[c+1]
    
    mov %r10, %r11
    add $2, %r11             # c-1
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm6  # p[c-1]
    
    subsd %xmm6, %xmm5
    andpd .LC_abs_mask(%rip), %xmm5  # d = |p[c+1] - p[c-1]|
    
    # Get pressure of c-2 and c+2
    mov %r10, %r11
    add $1, %r11             # c-2
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm7  # p[c-2]
    
    mov %r10, %r11
    add $5, %r11             # c+2
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm8  # p[c+2]
    
    subsd %xmm7, %xmm8
    andpd .LC_abs_mask(%rip), %xmm8  # |p[c+2] - p[c-2]|
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd .LC_1e_minus_99(%rip), %xmm9
    maxsd %xmm9, %xmm8
    divsd %xmm8, %xmm5      # b
    
    # z = d / (gamma[c] * p[c])
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm9  # gamma[c]
    mulsd %xmm4, %xmm9
    divsd %xmm9, %xmm5      # z = d / (gamma*p[c])
    
    # Get u[c+1] and u[c]
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm10  # u[c+1]
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm11  # u[c]
    
    # Check if u[c+1] < u[c]
    cmpltsd %xmm11, %xmm10
    
    # Coefficient calculation
    movsd .LC_0_85(%rip), %xmm6
    movsd .LC_0_10(%rip), %xmm7
    movsd .LC_0_75(%rip), %xmm8
    movsd .LC_0_50(%rip), %xmm9
    
    # This is complex - for now use simplified approach
    movsd .LC_one(%rip), %xmm12  # Default coefficient = 1
    
    # Store flattening coefficient
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm12, (%r9,%rax)
    
    inc %r10
    jmp flattening_loop
    
flattening_done:
    # Step 2: Reconstruction and Step 3: Riemann solver
    # Combined approach for efficiency
    
    xor %r10, %r10           # Face f = 0 to n
riemann_loop:
    cmp %r12, %r10
    jg riemann_done
    
    # Compute left and right states at face f
    # Left state is right-face of cell f-1, right state is left-face of cell f
    
    # Get states at face f (simplified computation)
    # Left cell: f-1, right cell: f
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax           # Cell f-1 offset in q
    lea (%r13,%rax), %r11    # Pointer to cell f-1
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax           # Cell f offset in q
    lea (%r13,%rax), %rcx    # Pointer to cell f
    
    # Simple averaging for now (actual implementation would use reconstruction)
    mov $0, %r8d
reconstruct_vars:
    cmp $7, %r8d
    jge reconstruct_done
    
    movsd (%r11,%r8), %xmm0
    movsd (%rcx,%r8), %xmm1
    addsd %xmm1, %xmm0
    divsd .LC_two(%rip), %xmm0
    
    mov %r8, %rax
    add %r10, %rax
    imul $8, %rax
    
    inc %r8d
    jmp reconstruct_vars
    
reconstruct_done:
    # Compute Riemann flux
    mov %r10, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    
    # Store dummy flux (all zeros for now)
    xorpd %xmm0, %xmm0
    mov $0, %r8d
zero_flux:
    cmp $5, %r8d
    jge zero_flux_done
    movsd %xmm0, (%rbx,%rax)
    add $8, %rax
    inc %r8d
    jmp zero_flux
    
zero_flux_done:
    inc %r10
    jmp riemann_loop
    
riemann_done:
    # Step 4: Viscosity
    # (Implementation would add viscosity if cvisc != 0)
    
    # Cleanup and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_1e_minus_99:
    .double 1e-99
.LC_0_85:
    .double 0.85
.LC_0_10:
    .double 0.10
.LC_0_75:
    .double 0.75
.LC_0_50:
    .double 0.50
.LC_one:
    .double 1.0
.LC_two:
    .double 2.0

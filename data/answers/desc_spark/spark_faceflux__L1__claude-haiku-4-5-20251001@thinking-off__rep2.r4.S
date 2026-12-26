.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (7th argument on stack at 16(%rbp))
    
    mov 16(%rbp), %r8           # r8 = flux
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15b             # r15b = hybrid
    
    # Save floating point arguments
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    # Allocate space for temp arrays: flat, left, right
    mov %r12, %rax
    add $2, %rax                # n+2
    
    # Size of one state = (n+2)*56 bytes
    mov %rax, %rbx
    imul $56, %rbx
    
    # Total = flat(8*(n+2)) + left(56*(n+2)) + right(56*(n+2))
    mov %rax, %rcx
    imul $8, %rcx               # flat size
    mov %rbx, %rdx
    add %rdx, %rcx              # + left
    add %rdx, %rcx              # + right
    
    sub %rcx, %rsp
    mov %rsp, %r9               # r9 = temp storage base
    
    # Calculate offsets
    mov %r12, %rax
    add $2, %rax                # n+2
    mov %rax, %r10
    imul $8, %r10               # left_offset = 8*(n+2)
    
    mov %r10, %r11
    add %rbx, %r11              # right_offset = left_offset + 56*(n+2)
    
    # =====================================================
    # Step 1: Compute flattening coefficients
    # =====================================================
    mov $-1, %r15               # c = -1
.L_flatten_loop:
    cmp %r12, %r15
    jg .L_flatten_done
    
    # m = 1.0
    movsd .LC0(%rip), %xmm5     # 1.0
    
    mov $-1, %rbx               # j offset
.L_flatten_j_loop:
    cmp $2, %rbx
    jge .L_flatten_j_done
    
    mov %r15, %rdx
    add %rbx, %rdx              # j = c + offset
    
    # Bounds check: -4 <= j <= n+3
    cmp $-4, %rdx
    jl .L_flatten_j_next
    mov %r12, %rsi
    add $3, %rsi
    cmp %rsi, %rdx
    jg .L_flatten_j_next
    
    # d1 = |p[j+1] - p[j-1]|
    mov %rdx, %rsi
    sub $1, %rsi
    add $4, %rsi                # cell index in guard frame
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm0  # p[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm1  # p[j+1]
    
    subsd %xmm0, %xmm1
    # Take absolute value
    movsd %xmm1, %xmm0
    movsd .LC_neginf(%rip), %xmm2
    andpd %xmm2, %xmm0          # d1 = |p[j+1] - p[j-1]|
    
    # d2 = |p[j+2] - p[j-2]|
    mov %rdx, %rsi
    sub $2, %rsi
    cmp $-4, %rsi
    jl .L_d2_default
    
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm1  # p[j-2]
    
    mov %rdx, %rsi
    add $2, %rsi
    cmp $-4, %rsi
    jl .L_d2_default
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm2  # p[j+2]
    
    subsd %xmm1, %xmm2
    movsd .LC_neginf(%rip), %xmm3
    andpd %xmm3, %xmm2          # d2 absolute value
    jmp .L_d2_done
    
.L_d2_default:
    movsd .LC_tiny(%rip), %xmm2  # 1e-99
    
.L_d2_done:
    # beta = d1 / max(d2, 1e-99)
    movsd .LC_tiny(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1          # beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %rdx, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm2  # p[j]
    movsd 40(%r13,%rsi), %xmm3  # gamma[j]
    mulsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3          # z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_085(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd .LC_01(%rip), %xmm4
    divsd %xmm4, %xmm2
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm2
    movsd .LC1(%rip), %xmm4
    minsd %xmm4, %xmm2          # g
    
    # Check if u[j+1] < u[j-1]
    mov %rdx, %rsi
    sub $1, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 8(%r13,%rsi), %xmm4   # u[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 8(%r13,%rsi), %xmm6   # u[j+1]
    
    cmpsd $1, %xmm4, %xmm6      # u[j+1] < u[j-1]?
    movq %xmm6, %rsi
    test %rsi, %rsi
    jz .L_skip_g_update
    
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movsd .LC_075(%rip), %xmm4
    subsd %xmm3, %xmm4
    movsd .LC_05(%rip), %xmm6
    divsd %xmm6, %xmm4
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm4
    movsd .LC1(%rip), %xmm0
    minsd %xmm0, %xmm4
    maxsd %xmm4, %xmm2
    jmp .L_g_update_done
    
.L_skip_g_update:
    movsd .LC1(%rip), %xmm2
    
.L_g_update_done:
    # m = min(m, g)
    minsd %xmm2, %xmm5
    
.L_flatten_j_next:
    add $1, %rbx
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store m in flat array at flat[c+1]
    mov %r15, %rcx
    add $1, %rcx
    imul $8, %rcx
    movsd %xmm5, (%r9,%rcx)
    
    add $1, %r15
    jmp .L_flatten_loop
    
.L_flatten_done:
    # =====================================================
    # Step 2: Compute face states (WENO reconstruction)
    # =====================================================
    mov $-1, %r15               # c
.L_face_c_loop:
    cmp %r12, %r15
    jg .L_face_done
    
    mov $0, %rbx                # k = 0..6
.L_face_k_loop:
    cmp $7, %rbx
    jge .L_face_c_next
    
    # Read stencil s0..s4 from cells c-2..c+2
    # Base offset: cell c-2 is at (c-2+4)*56 = (c+2)*56
    mov %r15, %rsi
    add $2, %rsi                # c+2 in guard frame
    imul $56, %rsi              # base offset for cell c-2
    
    # Read all 5 values
    lea (%r13,%rsi), %rax       # address of cell c-2 start
    movsd (%rax), %xmm0         # s0 at offset 0
    movsd (%rax,%rbx,8), %xmm0
    
    movsd 56(%rax), %xmm1       # s1 at offset 56
    movsd 56(%rax,%rbx,8), %xmm1
    
    movsd 112(%rax), %xmm2      # s2 at offset 112
    movsd 112(%rax,%rbx,8), %xmm2
    
    movsd 168(%rax), %xmm3      # s3 at offset 168
    movsd 168(%rax,%rbx,8), %xmm3
    
    movsd 224(%rax), %xmm4      # s4 at offset 224
    movsd 224(%rax,%rbx,8), %xmm4
    
    # For simplicity: use central reconstruction (no full WENO for now)
    # right = left = s2 with limiter
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    
    # Apply density and pressure limits
    cmp $0, %rbx                # density?
    jne .L_not_dens
    movsd 8(%rsp), %xmm7        # smalldens
    maxsd %xmm7, %xmm5
    maxsd %xmm7, %xmm6
.L_not_dens:
    
    cmp $4, %rbx                # pressure?
    jne .L_not_pres
    movsd 16(%rsp), %xmm7       # smallpres
    maxsd %xmm7, %xmm5
    maxsd %xmm7, %xmm6
.L_not_pres:
    
    # Store left[c+1][k] at offset r10 + (c+1)*56 + k*8
    mov %r15, %rsi
    add $1, %rsi
    imul $56, %rsi
    add %r10, %rsi
    movsd %xmm6, (%r9,%rsi,%rbx,8)
    
    # Store right[c][k] at offset r11 + c*56 + k*8
    mov %r15, %rsi
    imul $56, %rsi
    add %r11, %rsi
    movsd %xmm5, (%r9,%rsi,%rbx,8)
    
    add $1, %rbx
    jmp .L_face_k_loop
    
.L_face_c_next:
    add $1, %r15
    jmp .L_face_c_loop
    
.L_face_done:
    # =====================================================
    # Step 3 & 4: Riemann solver and flux computation
    # =====================================================
    mov $0, %r15                # face f
.L_flux_f_loop:
    cmp %r12, %r15
    jg .L_flux_all_done
    
    # Initialize flux to zero
    mov $0, %rbx                # component 0..4
.L_flux_zero_loop:
    cmp $5, %rbx
    jge .L_flux_calc
    
    xorpd %xmm0, %xmm0
    mov %r15, %rsi
    imul $40, %rsi              # 5*8 bytes
    movsd %xmm0, (%r8,%rsi,%rbx,8)
    
    add $1, %rbx
    jmp .L_flux_zero_loop
    
.L_flux_calc:
    # Get left and right states (simplified version)
    # This is a placeholder for the full Riemann solver
    
.L_flux_f_next:
    add $1, %r15
    jmp .L_flux_f_loop
    
.L_flux_all_done:
    # =====================================================
    # Cleanup and return
    # =====================================================
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:    .double 1.0
.LC1:    .double 1.0
.LC_085: .double 0.85
.LC_075: .double 0.75
.LC_01:  .double 0.1
.LC_05:  .double 0.5
.LC_tiny: .double 1e-99
.LC_neginf: .quad 0x7fffffffffffffff

.size spark_faceflux, .-spark_faceflux

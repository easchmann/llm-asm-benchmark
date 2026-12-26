.globl spark_faceflux
.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    # Save FP arguments
    movsd %xmm0, -8(%rsp)    # tiny
    movsd %xmm1, -16(%rsp)   # smalldens
    movsd %xmm2, -24(%rsp)   # smallpres
    movsd %xmm3, -32(%rsp)   # cvisc
    
    # Save integer arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov 16(%rbp), %rbx       # flux
    
    # Allocate working arrays: flat[n+2], right[(n+1)*7], left[(n+1)*7]
    mov %r12, %r8
    add $2, %r8
    imul $8, %r8             # size_flat = (n+2)*8
    mov %r8, %r9             # save size_flat in r9
    
    mov %r12, %r10
    add $1, %r10
    imul $56, %r10           # size_right = (n+1)*56
    
    mov %r8, %rax
    add %r10, %rax
    add %r10, %rax           # total = size_flat + 2*size_right
    
    sub %rax, %rsp
    mov %rsp, %rcx           # flat pointer
    lea (%rcx, %r9), %rdx    # right pointer
    lea (%rdx, %r10), %rsi   # left pointer
    
    # Step 1: Compute flattening coefficients for cells c = -1..n
    movsd .const_one(%rip), %xmm7
    mov $0, %r10
    mov %r12, %rax
    add $2, %rax
    
.init_flat:
    cmp %rax, %r10
    jge .flat_loop:
    movsd %xmm7, (%rcx, %r10, 8)
    inc %r10
    jmp .init_flat
    
.flat_loop:
    mov $-1, %r11            # c = -1
    
.flat_c_loop:
    cmp %r12, %r11
    jg .face_reconstruction
    
    movsd .const_one(%rip), %xmm4  # m = 1.0
    mov %r11, %r10
    sub $1, %r10             # j = c - 1
    
.flat_j_start:
    mov %r11, %rax
    sub $1, %rax
    cmp %rax, %r10           # check if j >= c-1
    jl .flat_j_loop_done
    
    mov %r11, %rax
    add $2, %rax
    cmp %rax, %r10           # check if j <= c+1
    jg .flat_j_loop_done
    
    # Process cell j for flattening
    mov %r10, %rax
    add $4, %rax             # adjust for q indexing (-4 to n+3)
    
    # Get p[j-1], p[j], p[j+1], p[j+2]
    mov %rax, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm0  # p[j-1]
    
    mov %rax, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm1  # p[j]
    
    mov %rax, %r8
    add $1, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm2  # p[j+1]
    
    mov %rax, %r8
    add $2, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm3  # p[j+2]
    
    mov %rax, %r8
    sub $2, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm5  # p[j-2]
    
    # Compute |p[j+1] - p[j-1]|
    movsd %xmm2, %xmm6
    subsd %xmm0, %xmm6
    movsd %xmm6, %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9
    maxsd %xmm9, %xmm8
    movsd %xmm8, %xmm6       # d1 = |p[j+1] - p[j-1]|
    
    # Compute |p[j+2] - p[j-2]|
    movsd %xmm3, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, %xmm9
    xorpd %xmm10, %xmm10
    subsd %xmm9, %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm9, %xmm8       # d2 = |p[j+2] - p[j-2]|
    
    # beta = d1 / max(d2, 1e-99)
    movsd .const_eps(%rip), %xmm9
    maxsd %xmm9, %xmm8
    movsd %xmm6, %xmm0
    divsd %xmm8, %xmm0       # beta
    
    # Get gamma[j]
    mov %rax, %r8
    imul $56, %r8
    movsd 40(%r13, %r8), %xmm9  # gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm1       # gamma * p[j]
    divsd %xmm1, %xmm10      # z
    
    # Compute g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .const_0p85(%rip), %xmm11
    subsd %xmm0, %xmm11      # 0.85 - beta
    movsd .const_0p1(%rip), %xmm0
    divsd %xmm0, %xmm11
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm11
    movsd .const_one(%rip), %xmm0
    minsd %xmm0, %xmm11      # g
    
    # Check if u[j+1] < u[j-1]
    mov %rax, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 8(%r13, %r8), %xmm12  # u[j-1]
    
    mov %rax, %r8
    add $1, %r8
    imul $56, %r8
    movsd 8(%r13, %r8), %xmm13  # u[j+1]
    
    comisd %xmm12, %xmm13
    jb .u_less
    
    # u[j+1] >= u[j-1]: g = 1
    movsd .const_one(%rip), %xmm11
    jmp .u_check_done
    
.u_less:
    # u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / 0.5))
    movsd .const_0p75(%rip), %xmm0
    subsd %xmm10, %xmm0      # 0.75 - z
    movsd .const_0p5(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .const_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    maxsd %xmm0, %xmm11
    
.u_check_done:
    # m = min(m, g)
    minsd %xmm11, %xmm4
    
    inc %r10
    jmp .flat_j_start
    
.flat_j_loop_done:
    # Store flat[c+1] = m
    mov %r11, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rcx, %rax)
    
    inc %r11
    jmp .flat_c_loop
    
.face_reconstruction:
    # Initialize flux array to zero
    mov %r12, %rax
    add $1, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.zero_flux_loop:
    cmp %rcx, %rax
    jle .zero_flux_done
    movsd %xmm0, (%rbx, %rcx)
    add $8, %rcx
    jmp .zero_flux_loop
    
.zero_flux_done:
    # TODO: Complete implementation of face reconstruction, Riemann solver, and artificial viscosity
    # For now, return with zeroed flux
    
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
.const_one:
    .double 1.0
.const_eps:
    .double 1.0e-99
.const_0p1:
    .double 0.1
.const_0p5:
    .double 0.5
.const_0p75:
    .double 0.75
.const_0p85:
    .double 0.85

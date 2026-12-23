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
    sub $96, %rsp
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov 16(%rbp), %rbx       # flux
    
    # Stack frame allocations (from top of stack downward)
    # -8: tiny
    # -16: smalldens
    # -24: smallpres  
    # -32: cvisc
    # -40 onwards: working arrays
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    # Allocate working space for flat, right, left arrays
    # flat needs (n+2) doubles = 8*(n+2) bytes
    # right needs (n+1)*7 doubles = 56*(n+1) bytes  
    # left needs (n+1)*7 doubles = 56*(n+1) bytes
    
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax           # size of flat array
    mov %rax, %r8           # save in r8
    
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax          # size of right or left array
    mov %rax, %r9           # save in r9
    
    # Calculate pointers
    lea -40(%rbp), %rcx     # flat array base
    lea (%rcx, %r8), %rdx   # right array base
    lea (%rdx, %r9), %rsi   # left array base
    
    # Initialize flat array to 1.0
    xorpd %xmm0, %xmm0
    movsd one(%rip), %xmm7
    mov $0, %rax
    mov %r12, %r10
    add $2, %r10
    
init_flat_loop:
    cmp %rax, %r10
    jle flat_loop_start
    movsd %xmm7, (%rcx, %rax, 8)
    add $8, %rax
    jmp init_flat_loop
    
flat_loop_start:
    mov $-1, %r11           # c = -1
    
flat_c_loop:
    cmp %r12, %r11
    jg face_reconstruction
    
    movsd one(%rip), %xmm4  # m = 1.0
    mov %r11, %r10
    sub $1, %r10            # j = c - 1
    
flat_j_loop:
    mov %r11, %rax
    add $2, %rax
    cmp %rax, %r10
    jg flat_j_done
    
    # Get cell index and load pressure values
    mov %r10, %rax
    add $4, %rax            # offset for q array (cells -4 to n+3)
    
    # Load pressures: p[j-2], p[j-1], p[j], p[j+1], p[j+2]
    mov %rax, %r8
    sub $2, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm5   # p[j-2]
    
    mov %rax, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm0   # p[j-1]
    
    mov %rax, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm1   # p[j]
    movsd 40(%r13, %r8), %xmm2   # gamma[j]
    
    mov %rax, %r8
    add $1, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm3   # p[j+1]
    movsd 8(%r13, %r8), %xmm6    # u[j+1]
    
    mov %rax, %r8
    add $2, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm9   # p[j+2]
    
    mov %rax, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 8(%r13, %r8), %xmm10   # u[j-1]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm7
    subsd %xmm0, %xmm7
    movsd %xmm7, %xmm11
    xorpd %xmm12, %xmm12
    subsd %xmm11, %xmm12
    maxsd %xmm12, %xmm11
    movsd %xmm11, %xmm7    # d1
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm9, %xmm11
    subsd %xmm5, %xmm11
    movsd %xmm11, %xmm12
    xorpd %xmm13, %xmm13
    subsd %xmm12, %xmm13
    maxsd %xmm13, %xmm12
    movsd %xmm12, %xmm11   # d2
    
    # beta = d1 / max(d2, 1e-99)
    movsd eps(%rip), %xmm12
    maxsd %xmm12, %xmm11
    movsd %xmm7, %xmm12
    divsd %xmm11, %xmm12   # beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm7, %xmm11
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    divsd %xmm13, %xmm11   # z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd val085(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd val01(%rip), %xmm12
    divsd %xmm12, %xmm13
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm13
    movsd one(%rip), %xmm12
    minsd %xmm12, %xmm13   # g
    
    # Check if u[j+1] < u[j-1]
    comisd %xmm10, %xmm6
    jb u_less_than
    
    # u[j+1] >= u[j-1]: g = 1
    movsd one(%rip), %xmm13
    jmp u_check_end
    
u_less_than:
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movsd val075(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd val05(%rip), %xmm14
    divsd %xmm14, %xmm12
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm12
    movsd one(%rip), %xmm14
    minsd %xmm14, %xmm12
    maxsd %xmm12, %xmm13
    
u_check_end:
    # m = min(m, g)
    minsd %xmm13, %xmm4
    
    inc %r10
    jmp flat_j_loop
    
flat_j_done:
    # Store flat[c+1] = m
    mov %r11, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rcx, %rax)
    
    inc %r11
    jmp flat_c_loop
    
face_reconstruction:
    # TODO: Implement face reconstruction, Riemann solver, artificial viscosity
    # Initialize flux to zero
    mov %r12, %rax
    add $1, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
zero_flux:
    cmp %rcx, %rax
    jle cleanup
    movsd %xmm0, (%rbx, %rcx)
    add $8, %rcx
    jmp zero_flux
    
cleanup:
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
one:
    .double 1.0
eps:
    .double 1.0e-99
val01:
    .double 0.1
val05:
    .double 0.5
val075:
    .double 0.75
val085:
    .double 0.85

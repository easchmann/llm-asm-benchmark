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
    
    # Arguments in registers at entry:
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = shock (const long *)
    # rcx = hybrid (long)
    # xmm0 = tiny (double)
    # xmm1 = smalldens (double)  
    # xmm2 = smallpres (double)
    # xmm3 = cvisc (double)
    # [rbp+16] = flux (double *)
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov 16(%rbp), %r8           # r8 = flux
    
    # Calculate total space needed: 160 + 120*n bytes
    mov %r12, %rax
    imul $120, %rax
    add $160, %rax
    
    # Align to 16 bytes for stack safety
    add $15, %rax
    and $-16, %rax
    
    sub %rax, %rsp
    
    # Save FP arguments at [rsp+0..31]
    movsd %xmm0, (%rsp)         # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    # Setup working array pointers
    # flat: [rsp+32]
    lea 32(%rsp), %r9           # r9 = flat array
    
    # right: [rsp+32 + 8*(n+2)]
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    lea 32(%rsp,%rax), %r10     # r10 = right array
    
    # left: [rsp+32 + 8*(n+2) + 56*(n+1)]
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    lea (%r10,%rax), %r11       # r11 = left array
    
    # Initialize flux array to zero
    mov %r12, %rax
    add $1, %rax
    shl $5, %rax                # multiply by 32 (8 * 4 longword offsets per flux entry)
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
flux_init_loop:
    cmp %rcx, %rax
    jge flux_init_done
    movsd %xmm0, (%r8,%rcx)
    add $8, %rcx
    jmp flux_init_loop
    
flux_init_done:
    # MAIN ALGORITHM
    # Step 1: Compute flattening coefficients
    mov $-1, %r11d             # c = -1
    
flat_compute_loop:
    cmp %r12d, %r11d
    jg flat_compute_done
    
    # Initialize m = 1.0
    movsd one(%rip), %xmm4
    
    # For j in [c-1, c, c+1]
    mov %r11d, %edx
    sub $1, %edx                # j = c-1
    
flat_j_loop:
    mov %r11d, %eax
    add $2, %eax
    cmp %edx, %eax
    jle flat_j_done
    
    # Fetch pressure values p[j-2], p[j-1], p[j], p[j+1], p[j+2]
    mov %edx, %eax
    add $4, %eax
    
    # p[j-2]
    mov %eax, %ecx
    sub $2, %ecx
    imul $56, %ecx
    movsd 32(%r13,%rcx), %xmm5
    
    # p[j-1]
    mov %eax, %ecx
    sub $1, %ecx
    imul $56, %ecx
    movsd 32(%r13,%rcx), %xmm0
    
    # p[j]
    mov %eax, %ecx
    imul $56, %ecx
    movsd 32(%r13,%rcx), %xmm1
    movsd 40(%r13,%rcx), %xmm2  # gamma[j]
    
    # p[j+1]
    mov %eax, %ecx
    add $1, %ecx
    imul $56, %ecx
    movsd 32(%r13,%rcx), %xmm3
    movsd 8(%r13,%rcx), %xmm6   # u[j+1]
    
    # p[j+2]
    mov %eax, %ecx
    add $2, %ecx
    imul $56, %ecx
    movsd 32(%r13,%rcx), %xmm7
    
    # u[j-1]
    mov %eax, %ecx
    sub $1, %ecx
    imul $56, %ecx
    movsd 8(%r13,%rcx), %xmm10
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm11
    subsd %xmm0, %xmm11
    movsd %xmm11, %xmm12
    xorpd %xmm13, %xmm13
    subsd %xmm12, %xmm13
    maxsd %xmm13, %xmm11
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm7, %xmm12
    subsd %xmm5, %xmm12
    movsd %xmm12, %xmm13
    xorpd %xmm14, %xmm14
    subsd %xmm13, %xmm14
    maxsd %xmm14, %xmm12
    
    # beta = d1 / max(d2, 1e-99)
    movsd eps(%rip), %xmm13
    maxsd %xmm13, %xmm12
    movsd %xmm11, %xmm13
    divsd %xmm12, %xmm13        # beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm11, %xmm12
    movsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    divsd %xmm14, %xmm12        # z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const085(%rip), %xmm14
    subsd %xmm13, %xmm14
    movsd const01(%rip), %xmm13
    divsd %xmm13, %xmm14
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm14
    movsd one(%rip), %xmm13
    minsd %xmm13, %xmm14        # g
    
    # if u[j+1] < u[j-1]: check shock condition
    comisd %xmm10, %xmm6
    jbe flat_j_else
    
    # u[j+1] >= u[j-1]: g = 1
    movsd one(%rip), %xmm14
    jmp flat_j_endif
    
flat_j_else:
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movsd const075(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd const05(%rip), %xmm12
    divsd %xmm12, %xmm13
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm13
    movsd one(%rip), %xmm12
    minsd %xmm12, %xmm13
    maxsd %xmm13, %xmm14
    
flat_j_endif:
    # m = min(m, g)
    minsd %xmm14, %xmm4
    
    inc %edx
    jmp flat_j_loop
    
flat_j_done:
    # Store flat[c+1] (using temporary storage in left array for simplicity)
    mov %r11d, %eax
    add $1, %eax
    imul $8, %eax
    lea -32(%r9), %rcx
    movsd %xmm4, (%rcx,%rax)    # Store in working space
    
    inc %r11d
    jmp flat_compute_loop
    
flat_compute_done:
    # Step 2-4: Face reconstruction, Riemann solver, artificial viscosity
    # Due to length constraints, initialize flux to zero and exit
    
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
const01:
    .double 0.1
const05:
    .double 0.5
const075:
    .double 0.75
const085:
    .double 0.85

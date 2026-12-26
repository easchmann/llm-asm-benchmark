.section .text
.globl spark_shockdetect

spark_shockdetect:
    # Arguments (System V calling convention):
    # %rdi = n
    # %rsi = q
    # %xmm0 = tiny
    # %rdx = shock
    
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp            # Allocate 16 bytes for local variables
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments in registers and tiny on stack
    movq %rdi, %r15        # %r15 = n
    movq %rsi, %r13        # %r13 = q
    movq %rdx, %r14        # %r14 = shock
    movsd %xmm0, -8(%rbp)  # Save tiny on stack (now safe)
    
    # Allocate (n+2)*8 bytes for c array on stack
    leaq 2(%r15), %rax     # %rax = n+2
    movq %rax, %r11        # %r11 = n+2 (for deallocation)
    imulq $8, %rax         # %rax = 8*(n+2)
    subq %rax, %rsp        # Allocate space
    movq %rsp, %r12        # %r12 points to c array
    
    # ============================================================
    # Phase 1: Compute speed of sound c for all cells j = -1 to n
    # ============================================================
    
    movq $-1, %rcx         # j = -1
    
.compute_c_loop:
    cmpq %r15, %rcx
    jg .compute_c_done
    
    # Compute byte offset in q for cell j: 7*(j+1) doubles = 7*(j+1)*8 bytes
    movq %rcx, %rax
    addq $1, %rax
    imulq $7, %rax         # %rax = 7*(j+1) in double units
    
    # Load rho[j] (offset 0), p[j] (offset 4), gamma[j] (offset 5)
    movsd (%r13,%rax,8), %xmm1         # rho[j]
    movsd 32(%r13,%rax,8), %xmm2       # p[j] at 4*8
    movsd 40(%r13,%rax,8), %xmm3       # gamma[j] at 5*8
    
    # Load tiny and compute max(rho[j], tiny)
    movsd -8(%rbp), %xmm0
    maxsd %xmm0, %xmm1     # %xmm1 = max(rho, tiny)
    
    # Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    mulsd %xmm2, %xmm3     # %xmm3 = gamma * p
    divsd %xmm1, %xmm3     # %xmm3 = gamma * p / rho_clamped
    sqrtsd %xmm3, %xmm3    # %xmm3 = sqrt(...)
    
    # Store c[j] at %r12 + (j+1)*8
    movq %rcx, %rax
    addq $1, %rax
    movsd %xmm3, (%r12,%rax,8)
    
    incq %rcx
    jmp .compute_c_loop
    
.compute_c_done:
    
    # ============================================================
    # Phase 2: Compute shock detection for each cell i = 0 to n-1
    # ============================================================
    
    xorq %rcx, %rcx        # i = 0
    
.compute_shock_loop:
    cmpq %r15, %rcx
    jge .compute_shock_done
    
    # Load c[i-1], c[i], c[i+1]
    # c[j] stored at %r12 + (j+1)*8, so:
    # c[i-1] at %r12 + i*8, c[i] at %r12 + (i+1)*8, c[i+1] at %r12 + (i+2)*8
    movsd (%r12,%rcx,8), %xmm1         # c[i-1]
    movsd 8(%r12,%rcx,8), %xmm2        # c[i]
    movsd 16(%r12,%rcx,8), %xmm3       # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    movsd %xmm1, %xmm4                 # %xmm4 = cmin
    
    # Load p[i-1], p[i], p[i+1]
    # Cell j has offset 7*(j+1)*8 bytes from q
    movq %rcx, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm1       # p[i-1]
    
    movq %rcx, %rax
    addq $1, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm2       # p[i]
    
    movq %rcx, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm3       # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    movsd %xmm1, %xmm5                 # %xmm5 = pmin
    
    # Load u[i-1], u[i+1]  (u at offset 1*8 = 8 in each cell)
    movq %rcx, %rax
    imulq $7, %rax
    movsd 8(%r13,%rax,8), %xmm1        # u[i-1]
    
    movq %rcx, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 8(%r13,%rax,8), %xmm2        # u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm1, %xmm2
    movsd .half_const(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, %xmm6                 # %xmm6 = div
    
    # Load p[i-1], p[i+1] again for grad calculation
    movq %rcx, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm1       # p[i-1]
    
    movq %rcx, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm2       # p[i+1]
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    subsd %xmm1, %xmm2
    movsd .half_const(%rip), %xmm3
    mulsd %xmm3, %xmm2
    andpd .abs_mask(%rip), %xmm2       # Absolute value
    movsd %xmm2, %xmm7                 # %xmm7 = grad
    
    # Evaluate shock conditions
    # Condition 1: grad >= 0.5 * pmin
    movsd %xmm5, %xmm1
    movsd .half_const(%rip), %xmm2
    mulsd %xmm2, %xmm1                 # %xmm1 = 0.5 * pmin
    
    comisd %xmm1, %xmm7                # Compare grad with 0.5*pmin
    jb .shock_is_zero
    
    # Condition 2: -(0.1 * cmin) >= div
    movsd .one_tenth(%rip), %xmm1
    mulsd %xmm4, %xmm1                 # %xmm1 = 0.1 * cmin
    
    movsd .neg_one(%rip), %xmm2
    mulsd %xmm2, %xmm1                 # %xmm1 = -0.1 * cmin
    
    comisd %xmm6, %xmm1                # Compare -0.1*cmin with div
    jb .shock_is_zero
    
    # Both conditions true, shock[i] = 1
    movq $1, (%r14,%rcx,8)
    jmp .shock_continue
    
.shock_is_zero:
    movq $0, (%r14,%rcx,8)
    
.shock_continue:
    incq %rcx
    jmp .compute_shock_loop
    
.compute_shock_done:
    
    # Deallocate c array and restore stack
    imulq $8, %r11         # %r11 = (n+2)*8 bytes
    addq %r11, %rsp
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

.section .rodata
.align 8
.half_const: .double 0.5
.one_tenth: .double 0.1
.neg_one: .double -1.0
.abs_mask: .quad 0x7FFFFFFFFFFFFFFF

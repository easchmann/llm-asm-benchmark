.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # shock

    # Allocate stack for c array (n+2 doubles)
    leaq 2(%rdi), %rax       # n+2
    shlq $3, %rax            # *8 = bytes
    subq %rax, %rsp
    movq %rsp, %rbx          # c array base

    # Precompute constants
    vmovsd .L_half(%rip), %xmm8
    vmovsd .L_point1(%rip), %xmm9
    
    # Compute c[j] for j=-1..n
    movq $-1, %r9            # j = -1
.L_c_loop:
    cmpq %r15, %r9
    jg .L_c_done

    # Compute address for cell j: q + 56*(j+1)
    leaq 1(%r9), %rax        # j+1
    imulq $56, %rax, %rax
    addq %r13, %rax

    # Load gamma (offset 48), p (offset 32), rho (offset 0)
    movsd 48(%rax), %xmm0    # gamma
    movsd 32(%rax), %xmm1    # p
    movsd 0(%rax), %xmm2     # rho

    # rho_max = max(rho, tiny)
    vmaxsd %xmm2, %xmm0, %xmm2  # max(rho, tiny) - careful: tiny in xmm0, but we need gamma
    # Reload gamma
    movsd 48(%rax), %xmm3
    # Now xmm3 = gamma, xmm1 = p, xmm2 = max(rho, tiny)
    
    # Compute gamma * p / rho_max
    vmulsd %xmm1, %xmm3, %xmm3  # gamma * p
    vdivsd %xmm2, %xmm3, %xmm3  # (gamma*p)/rho_max
    vsqrtsd %xmm3, %xmm3, %xmm3 # sqrt
    
    # Store c[j] at index j+1 (since j ranges -1..n)
    leaq 1(%r9), %rax          # j+1
    movsd %xmm3, (%rbx,%rax,8)  # c[j+1]
    
    incq %r9
    jmp .L_c_loop

.L_c_done:
    # Compute shock for i=0..n-1
    xorq %r12, %r12         # i = 0

.L_shock_loop:
    cmpq %r15, %r12
    jge .L_done

    # Load p[i-1], p[i], p[i+1]
    # Address for cell k: q + 56*(k+1)
    
    # p[i-1]: cell index i-1, address q+56*i
    movq %r12, %rax         # i
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm0   # p[i-1]

    # p[i]: cell index i, address q+56*(i+1)
    leaq 1(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm1   # p[i]

    # p[i+1]: cell index i+1, address q+56*(i+2)
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm2   # p[i+1]

    # pmin = min(p[i-1], p[i], p[i+1])
    vminsd %xmm1, %xmm0, %xmm0
    vminsd %xmm2, %xmm0, %xmm0   # xmm0 = pmin

    # cmin = min(c[i-1], c[i], c[i+1])
    # c indices: c[i-1] stored at index i, c[i] at index i+1, c[i+1] at index i+2
    movsd (%rbx,%r12,8), %xmm3    # c[i-1] (at index i)
    movsd 8(%rbx,%r12,8), %xmm4   # c[i] (at index i+1)
    movsd 16(%rbx,%r12,8), %xmm5  # c[i+1] (at index i+2)
    vminsd %xmm4, %xmm3, %xmm3
    vminsd %xmm5, %xmm3, %xmm3    # xmm3 = cmin

    # div = 0.5*(u[i+1] - u[i-1])
    # u[i+1]: cell i+1, address q+56*(i+2), offset 8
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm6    # u[i+1]

    # u[i-1]: cell i-1, address q+56*i, offset 8
    movq %r12, %rax         # i
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm7    # u[i-1]

    vsubsd %xmm7, %xmm6, %xmm6   # u[i+1]-u[i-1]
    vmulsd %xmm8, %xmm6, %xmm6   # 0.5*(u[i+1]-u[i-1]) -> xmm6 = div

    # grad = |0.5*(p[i+1] - p[i-1])|
    # p[i+1]: already loaded in xmm2
    movsd 32(%rax), %xmm7   # p[i-1] (using previous address)
    vsubsd %xmm7, %xmm2, %xmm7   # p[i+1]-p[i-1]
    vmulsd %xmm8, %xmm7, %xmm7   # 0.5*(p[i+1]-p[i-1])
    vandpd .L_abs_mask(%rip), %xmm7, %xmm7  # absolute value -> xmm7 = grad

    # Condition 1: grad >= 0.5 * pmin
    vmulsd %xmm8, %xmm0, %xmm0   # 0.5*pmin
    vucomisd %xmm0, %xmm7        # compare grad (xmm7) with 0.5*pmin (xmm0)
    jb .L_noshock               # grad < 0.5*pmin -> no shock

    # Condition 2: -(0.1 * cmin) >= div  =>  -0.1*cmin >= div
    # Compute -0.1*cmin
    vmulsd %xmm9, %xmm3, %xmm1   # 0.1*cmin
    vxorpd .L_sign_mask(%rip), %xmm1, %xmm1  # negate -> -0.1*cmin

    # Check: div <= -0.1*cmin
    vucomisd %xmm1, %xmm6        # compare div (xmm6) with -0.1*cmin (xmm1)
    ja .L_noshock               # div > -0.1*cmin -> no shock

    # shock[i] = 1
    movq $1, (%r14,%r12,8)
    jmp .L_next

.L_noshock:
    movq $0, (%r14,%r12,8)

.L_next:
    incq %r12
    jmp .L_shock_loop

.L_done:
    # Restore stack
    leaq 2(%r15), %rax
    shlq $3, %rax
    addq %rax, %rsp

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.L_half:    .double 0.5
.L_point1:  .double 0.1
.L_abs_mask: .quad 0x7FFFFFFFFFFFFFFF
.L_sign_mask: .quad 0x8000000000000000

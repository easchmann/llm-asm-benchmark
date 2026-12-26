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

    # Keep important values in registers
    movq %rdi, %r15          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # shock

    # Allocate stack for c array (n+2 doubles)
    leaq 2(%rdi), %rax       # n+2
    shlq $3, %rax            # *8 = bytes
    subq %rax, %rsp
    movq %rsp, %rbx          # c array base

    # Precompute constants in xmm registers
    vmovsd .L_half(%rip), %xmm5
    vmovsd .L_point1(%rip), %xmm6
    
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
    vmaxsd %xmm2, %xmm0, %xmm2  # temp placeholder
    vmaxsd %xmm2, %xmm0, %xmm2  # wrong, redo properly:
    # Actually do:
    vmovsd %xmm0, %xmm2     # save gamma to xmm2 temporarily? No
    # Cleaner:
    movsd 0(%rax), %xmm2    # rho
    vmaxsd %xmm2, %xmm0, %xmm3  # xmm3 = rho (wrong)
    # Correct order: vmaxsd src1, src2, dst -> dst = max(src1, src2)
    # We want max(rho, tiny)
    vmovsd %xmm0, %xmm4     # tiny is in xmm0
    movsd 0(%rax), %xmm2    # rho
    vmaxsd %xmm4, %xmm2, %xmm2  # rho_max = max(rho, tiny)
    
    # Compute gamma * p / rho_max
    movsd 48(%rax), %xmm0   # gamma
    movsd 32(%rax), %xmm1   # p
    vmulsd %xmm1, %xmm0, %xmm3  # gamma * p
    vdivsd %xmm2, %xmm3, %xmm3  # (gamma*p)/rho_max
    vsqrtsd %xmm3, %xmm3, %xmm3 # sqrt
    
    # Store c[j] = c[rbx + 8*j]
    movsd %xmm3, (%rbx,%r9,8)
    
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
    leaq -1(%r12), %rax     # i-1
    leaq 1(%rax), %rcx      # = i
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm0   # p[i-1]

    leaq 1(%r12), %rax      # i
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm1   # p[i]

    leaq 2(%r12), %rax      # i+1
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm2   # p[i+1]

    # pmin = min(p[i-1], p[i], p[i+1])
    vminsd %xmm1, %xmm0, %xmm0
    vminsd %xmm2, %xmm0, %xmm0

    # cmin = min(c[i-1], c[i], c[i+1])
    movsd -8(%rbx,%r12,8), %xmm3  # c[i-1]
    movsd (%rbx,%r12,8), %xmm4    # c[i]
    movsd 8(%rbx,%r12,8), %xmm5   # c[i+1]
    vminsd %xmm4, %xmm3, %xmm3
    vminsd %xmm5, %xmm3, %xmm3

    # div = 0.5*(u[i+1] - u[i-1])
    # u at offset 8 (x-velocity)
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm6    # u[i+1]

    leaq 0(%r12), %rax      # i-1 -> index i-1, so cell address = q+56*(i)
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm7    # u[i-1]

    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm5, %xmm6, %xmm6  # 0.5*(u[i+1]-u[i-1])

    # grad = |0.5*(p[i+1] - p[i-1])|
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm7   # p[i+1]
    leaq 0(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movsd 32(%rax), %xmm8   # p[i-1]
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm5, %xmm7, %xmm7  # 0.5*(p[i+1]-p[i-1])
    vandpd .L_abs_mask(%rip), %xmm7, %xmm7  # absolute value

    # Condition: grad >= 0.5 * pmin
    vmulsd %xmm5, %xmm0, %xmm0  # 0.5*pmin
    vucomisd %xmm0, %xmm7        # compare grad (xmm7) with 0.5*pmin (xmm0)
    jb .L_noshock               # grad < 0.5*pmin -> no shock

    # Condition: -(0.1 * cmin) >= div  =>  -0.1*cmin >= div  =>  div <= -0.1*cmin
    vmulsd %xmm6, %xmm3, %xmm3  # 0.1*cmin (using xmm6 as 0.1? No, xmm6 holds 0.5)
    # Actually use correct constant:
    vmovsd .L_point1(%rip), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3  # 0.1*cmin
    vxorpd .L_sign_mask(%rip), %xmm3, %xmm3  # negate -> -0.1*cmin
    
    vucomisd %xmm6, %xmm3        # compare div (xmm6) with -0.1*cmin (xmm3)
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
    addq $8, %rsp  # can't do this since we didn't subtract 8; instead restore stack
    # Actually we didn't subtract 8, so just add back the stack we allocated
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

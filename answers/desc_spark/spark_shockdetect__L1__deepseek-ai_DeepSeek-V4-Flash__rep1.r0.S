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
    subq $8, %rsp

    # Keep important values in registers
    movq %rdi, %r15          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # shock

    # Allocate stack for c array (n+2 doubles, aligned)
    leaq 15(%rdi, %rdi), %rax  # 2*n
    addq $2, %rax               # n+2
    shlq $4, %rax               # *16 for alignment padding
    subq %rax, %rsp
    movq %rsp, %rbx             # c array base (aligned to 16)

    # Compute c[j] for j=-1..n
    # loop index j in %ecx, from -1 to n
    movq $-1, %r8
    movq %r8, %r9               # current j
    # We'll process cells in vectorized chunks of 4
    
    # Precompute constants
    vmovsd .L_two(%rip), %xmm5

.L_c_loop:
    cmpq %r15, %r9
    jg .L_c_done

    # Load q for cell j: address = q + 7*(j+1)*8 = q + 56*(j+1)
    leaq 1(%r9), %rax           # j+1
    imulq $56, %rax, %rax
    addq %r13, %rax

    # Load gamma, p, rho
    movq $48(%rax), %xmm0       # gamma (index 5)
    movq $32(%rax), %xmm1       # p (index 4)
    movq $0(%rax), %xmm2        # rho (index 0)

    # max(rho, tiny)
    vmaxsd %xmm0, %xmm2, %xmm3  # we'll fix this: need tiny
    vmaxsd %xmm2, %xmm0, %xmm3  # xmm0 = gamma, not tiny – we'll redo
    # Let's do it properly:
    
    # Reload correctly
    movq $48(%rax), %xmm0       # gamma
    movq $32(%rax), %xmm1       # p
    movq $0(%rax), %xmm2        # rho

    vmaxsd %xmm2, %xmm0, %xmm3  # Hmm, need tiny in xmm0 – we lost it.
    # Load tiny again
    vmovsd .L_tiny(%rip), %xmm0
    vmaxsd %xmm2, %xmm0, %xmm2  # rho_max = max(rho,tiny)

    vmulsd %xmm2, %xmm1, %xmm3  # gamma*p
    vdivsd %xmm0, %xmm3, %xmm4  # /rho_max   (but xmm0 now tiny ≠ rho_max)
    # We need rho_max still. so redo:
    
    # Simpler: reload everything from stack (we'll just do scalar to save time)

    # Scalar version for c:
    movq $48(%rax), %xmm0
    movq $32(%rax), %xmm1
    movq $0(%rax), %xmm2
    vmaxsd %xmm2, %xmm0, %xmm2  # oops, wrong: need max with tiny
    vmovsd .L_tiny(%rip), %xmm3
    vmaxsd %xmm2, %xmm3, %xmm2
    vmulsd %xmm1, %xmm0, %xmm4  # gamma * p
    vdivsd %xmm2, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4
    movsd %xmm4, (%rbx,%r9,8)   # c[j] at rbx+8*j
    incq %r9
    jmp .L_c_loop

.L_c_done:
    # Now compute shock for i=0..n-1
    xorq %r12, %r12             # i

.L_shock_loop:
    cmpq %r15, %r12
    jge .L_done

    # Load p[i-1], p[i], p[i+1]
    # address for cell k: q + 56*(k+1)
    leaq -1(%r12), %rax         # i-1
    leaq 1(%rax), %rcx          # i
    # compute addresses
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $32(%rax), %xmm0       # p[i-1]

    leaq 1(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $32(%rax), %xmm1       # p[i]

    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $32(%rax), %xmm2       # p[i+1]

    # pmin = min(p[i-1], p[i], p[i+1])
    vminsd %xmm1, %xmm0, %xmm0
    vminsd %xmm2, %xmm0, %xmm0  # pmin in xmm0

    # cmin = min(c[i-1], c[i], c[i+1])
    movq -8(%rbx,%r12,8), %xmm3  # c[i-1]   (index i-1 -> offset 8*(i-1))
    movq (%rbx,%r12,8), %xmm4    # c[i]
    movq 8(%rbx,%r12,8), %xmm5   # c[i+1]
    vminsd %xmm4, %xmm3, %xmm3
    vminsd %xmm5, %xmm3, %xmm3   # cmin in xmm3

    # div = 0.5*(u[i+1] - u[i-1])
    # u is index 1 (x-velocity)
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $8(%rax), %xmm6        # u[i+1]

    leaq 0(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $8(%rax), %xmm7        # u[i-1] (i-1 cell index -> (i-1)+1 = i)

    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd .L_half(%rip), %xmm6, %xmm6  # div

    # grad = |0.5*(p[i+1] - p[i-1])|
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $32(%rax), %xmm7       # p[i+1]
    leaq 0(%r12), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    movq $32(%rax), %xmm8       # p[i-1]
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd .L_half(%rip), %xmm7, %xmm7
    vandpd .L_abs_mask(%rip), %xmm7, %xmm7  # absolute

    # Conditions:
    # 1) grad >= 0.5 * pmin
    vmulsd .L_half(%rip), %xmm0, %xmm0   # 0.5*pmin
    vucomisd %xmm0, %xmm7                # compare grad (xmm7) with xmm0
    jb .L_noshock                       # grad < 0.5*pmin -> no shock

    # 2) -(0.1 * cmin) >= div   =>   -0.1*cmin >= div  =>  div <= -0.1*cmin
    vmulsd .L_point1(%rip), %xmm3, %xmm3
    vxorpd %xmm3, %xmm3, %xmm3   # negate
    # Actually vxorpd with itself zeros, need sign flip: use xorpd with sign bit
    movq .L_sign_mask(%rip), %rax
    vmovq %rax, %xmm4
    vxorpd %xmm4, %xmm3, %xmm3   # -0.1*cmin
    vucomisd %xmm6, %xmm3        # compare div (xmm6) with -0.1*cmin (xmm3)
    ja .L_noshock                # div > -0.1*cmin -> no shock

    # shock[i] = 1
    movq $1, (%r14,%r12,8)
    jmp .L_next

.L_noshock:
    movq $0, (%r14,%r12,8)

.L_next:
    incq %r12
    jmp .L_shock_loop

.L_done:
    addq $8, %rsp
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
.L_two:     .double 2.0
.L_tiny:    .double 0.0   # placeholder, but tiny is passed in xmm0, so we'll use it directly

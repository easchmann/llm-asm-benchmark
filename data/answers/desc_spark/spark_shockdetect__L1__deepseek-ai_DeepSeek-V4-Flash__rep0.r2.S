.globl spark_shockdetect

.text

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock

    push %rbp
    movq %rsp, %rbp
    
    # Allocate stack for c array: (n+2) doubles
    leaq 2(%rdi), %rax            # n+2
    shlq $3, %rax                 # *8 = bytes
    subq %rax, %rsp
    andq $-32, %rsp               # align to 32 bytes
    
    movq %rsp, %r8                # r8 = c array base (index 0 = c[-1], index 1 = c[0], etc.)
    
    # Compute c[j] for j = -1 to n (indices 0 to n+1)
    xorl %r9d, %r9d               # loop index 0..n+1
    movq %rdi, %r10
    addq $2, %r10                 # n+2 iterations
    
.Lc_loop:
    # Cell j = r9 - 1
    # q_base = q + 7*(j+1)*8 = q + 7*r9*8
    movq %r9, %rcx
    imulq $7, %rcx, %rcx
    leaq (%rsi,%rcx,8), %rcx      # base pointer for this cell
    
    # Load gamma, pressure, density
    movsd 40(%rcx), %xmm1         # gamma
    movsd 32(%rcx), %xmm2         # pressure
    movsd 0(%rcx), %xmm3          # density
    
    # max(rho, tiny)
    maxsd %xmm0, %xmm3
    
    # c = sqrt(gamma * p / max(rho, tiny))
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    sqrtsd %xmm1, %xmm1
    
    # Store c[r9]
    movsd %xmm1, (%r8,%r9,8)
    
    incq %r9
    cmpq %r10, %r9
    jne .Lc_loop
    
    # Main loop: for i = 0 to n-1
    xorl %r11d, %r11d             # i
    
.Lshock_loop:
    # Compute cell i-1 base: q + 7*i*8
    movq %r11, %rax
    imulq $7, %rax, %rax
    leaq (%rsi,%rax,8), %rcx      # rcx = base for cell i-1
    
    # cell i base: q + 7*(i+1)*8 = rcx + 56
    movq %rcx, %r8                # save i-1 base temporarily (use another reg)
    addq $56, %rcx                # rcx = base for cell i
    movq %rcx, %r9                # save i base temporarily
    addq $56, %rcx                # rcx = base for cell i+1
    
    # Load pressures: p[i-1], p[i], p[i+1] at offset 32
    movsd 32(%r8), %xmm1          # p[i-1]
    movsd 32(%r9), %xmm2          # p[i]
    movsd 32(%rcx), %xmm3         # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1            # xmm1 = pmin
    
    # c indices: c[i-1] at c_array[i], c[i] at c_array[i+1], c[i+1] at c_array[i+2]
    movq %r11, %rax
    incq %rax                     # index for c[i-1]
    
    movsd (%rsp,%rax,8), %xmm4    # c[i-1]
    movsd 8(%rsp,%rax,8), %xmm5   # c[i]
    movsd 16(%rsp,%rax,8), %xmm6  # c[i+1]
    
    minsd %xmm5, %xmm4
    minsd %xmm6, %xmm4            # xmm4 = cmin
    
    # div = 0.5 * (u[i+1] - u[i-1])
    movsd 8(%rcx), %xmm5          # u[i+1]  (rcx still points to i+1)
    movsd 8(%r8), %xmm6           # u[i-1]  (r8 still points to i-1)
    subsd %xmm6, %xmm5
    mulsd .Lhalf(%rip), %xmm5     # xmm5 = div
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    movsd 32(%rcx), %xmm6
    movsd 32(%r8), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lhalf(%rip), %xmm6
    andpd .Labsmask(%rip), %xmm6  # xmm6 = grad (absolute value)
    
    # Check 1: grad >= 0.5 * pmin
    mulsd .Lhalf(%rip), %xmm1     # 0.5 * pmin
    comisd %xmm1, %xmm6           # compare grad with 0.5*pmin
    jb .Lno_shock                 # if grad < 0.5*pmin, no shock
    
    # Check 2: -(0.1 * cmin) >= div
    mulsd .Lpoint1(%rip), %xmm4   # 0.1 * cmin
    xorpd %xmm7, %xmm7
    subsd %xmm4, %xmm7            # xmm7 = -(0.1*cmin)
    comisd %xmm5, %xmm7           # compare -(0.1*cmin) with div
    jb .Lno_shock                 # if -(0.1*cmin) < div, no shock
    
    # Set shock[i] = 1
    movq $1, (%rdx,%r11,8)
    jmp .Lnext
    
.Lno_shock:
    movq $0, (%rdx,%r11,8)
    
.Lnext:
    incq %r11
    cmpq %rdi, %r11
    jl .Lshock_loop               # loop while i < n
    
    leave
    ret

.section .rodata
.align 8
.Lhalf:      .double 0.5
.Lpoint1:    .double 0.1
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff

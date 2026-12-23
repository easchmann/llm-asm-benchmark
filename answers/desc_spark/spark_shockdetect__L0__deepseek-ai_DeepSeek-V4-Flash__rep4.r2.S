    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = tiny (double)
    #   rdx = shock (long*)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Set up stack frame
    movq %rsp, %rbp
    subq $128, %rsp
    
    # Store arguments in stack locals
    movq %rdi, -8(%rbp)     # n
    movq %rsi, -16(%rbp)    # q
    movq %rdx, -24(%rbp)    # shock
    movsd %xmm0, -32(%rbp)  # tiny
    
    # Precompute cell stride in bytes: 7 * 8 = 56
    movq $56, %r15
    
    # Loop over i from 0 to n-1
    movq $0, %rcx        # i = 0
.Lloop_i:
    movq -8(%rbp), %rax  # n
    cmpq %rax, %rcx
    jge .Lend_loop
    
    # Initialize minp = DBL_MAX, minc = DBL_MAX
    movabsq $0x7fefffffffffffff, %r8
    movq %r8, -40(%rbp)  # minp
    movq %r8, -48(%rbp)  # minc
    
    # Loop over ii = i-1 to i+1
    leaq -1(%rcx), %rsi  # ii = i-1
.Lloop_ii:
    # Compute offset = 7*(ii+1)*8
    leaq 1(%rsi), %rax   # ii+1
    imulq %r15, %rax     # *56
    movq -16(%rbp), %rbx # q base
    addq %rbx, %rax      # q + offset
    
    # Load density at offset 0
    movsd (%rax), %xmm1
    
    # r_eff = (density > tiny) ? density : tiny
    movsd -32(%rbp), %xmm2   # tiny
    ucomisd %xmm2, %xmm1
    jbe .Luse_tiny
    movsd %xmm1, %xmm3
    jmp .Ldensity_ready
.Luse_tiny:
    movsd %xmm2, %xmm3
.Ldensity_ready:
    
    # Load pressure (offset 4*8=32)
    movsd 32(%rax), %xmm4
    # Load gamma (offset 5*8=40)
    movsd 40(%rax), %xmm5
    
    # Compute sound speed: sqrt(gamma * pressure / r_eff)
    mulsd %xmm4, %xmm5     # gamma * pressure
    divsd %xmm3, %xmm5     # / r_eff
    sqrtsd %xmm5, %xmm6    # sqrt
    
    # Update minc
    movsd -48(%rbp), %xmm7
    ucomisd %xmm6, %xmm7
    jbe .Lminc_keep
    movsd %xmm6, -48(%rbp)
.Lminc_keep:
    
    # Update minp
    movsd -40(%rbp), %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lminp_keep
    movsd %xmm4, -40(%rbp)
.Lminp_keep:
    
    # Next ii
    incq %rsi
    leaq 1(%rcx), %rax     # i+1
    cmpq %rax, %rsi
    jle .Lloop_ii
    
    # Compute divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
    # Q(i+1,VELX) = q[7*(i+2)+1]
    leaq 2(%rcx), %rax     # i+2
    imulq %r15, %rax
    movq -16(%rbp), %rbx
    addq %rbx, %rax
    movsd 8(%rax), %xmm9   # Q(i+1,VELX)
    
    # Q(i-1,VELX) = q[7*i+1]
    leaq (%rcx), %rax      # i
    imulq %r15, %rax
    movq -16(%rbp), %rbx
    addq %rbx, %rax
    movsd 8(%rax), %xmm10  # Q(i-1,VELX)
    
    subsd %xmm10, %xmm9
    mulsd .Lhalf(%rip), %xmm9
    movsd %xmm9, -56(%rbp) # store divv
    
    # Compute gradp = |0.5 * (Q(i+1,PRES) - Q(i-1,PRES))|
    leaq 2(%rcx), %rax     # i+2
    imulq %r15, %rax
    movq -16(%rbp), %rbx
    addq %rbx, %rax
    movsd 32(%rax), %xmm11 # Q(i+1,PRES)
    
    leaq (%rcx), %rax      # i
    imulq %r15, %rax
    movq -16(%rbp), %rbx
    addq %rbx, %rax
    movsd 32(%rax), %xmm12 # Q(i-1,PRES)
    
    subsd %xmm12, %xmm11
    mulsd .Lhalf(%rip), %xmm11
    # Absolute value: clear sign bit
    movq %xmm11, %rax
    btrq $63, %rax         # clear bit 63 (sign bit)
    movq %rax, %xmm11
    movsd %xmm11, -64(%rbp) # gradp
    
    # Check first condition: gradp >= 0.5 * minp
    movsd -40(%rbp), %xmm13
    mulsd .Lhalf(%rip), %xmm13
    ucomisd %xmm13, %xmm11
    jb .Lshock_false        # gradp < 0.5*minp -> false
    
    # Check second condition: -(0.1 * minc) >= divv
    movsd -48(%rbp), %xmm14
    mulsd .Lpoint1(%rip), %xmm14
    movsd -56(%rbp), %xmm9  # reload divv
    xorps %xmm15, %xmm15
    subsd %xmm14, %xmm15    # -0.1*minc
    ucomisd %xmm9, %xmm15
    jb .Lshock_false        # divv > -0.1*minc -> false
    
    # Both conditions true -> shock[i] = 1
    movq -24(%rbp), %rax
    movq $1, (%rax,%rcx,8)
    jmp .Lnext_i
    
.Lshock_false:
    movq -24(%rbp), %rax
    movq $0, (%rax,%rcx,8)
    
.Lnext_i:
    incq %rcx
    jmp .Lloop_i
    
.Lend_loop:
    # Epilogue
    movq %rbp, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
.Lhalf: .double 0.5
.Lpoint1: .double 0.1

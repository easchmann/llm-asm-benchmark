    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = tiny (double)
    #   rdx = shock (long*)
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rdi
    pushq %rsi
    pushq %rdx
    
    # This is a large function; we'll use stack for local variables
    # Offset layout for local variables:
    #   -8(%rbp): savings for caller's rbp (we'll use rbp for stack frame)
    #   -16(%rbp): tiny (double)
    #   -24(%rbp): minp
    #   -32(%rbp): minc
    #   -40(%rbp): divv
    #   -48(%rbp): gradp
    #   -56(%rbp): loop counter i
    #   -64(%rbp): temporary
    
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    
    # Store args to stack for later use
    movq %rdi, -56(%rbp)    # n
    movq %rsi, -64(%rbp)    # q
    movq %rdx, -72(%rbp)    # shock
    movsd %xmm0, -16(%rbp)  # tiny
    
    # Precompute 7 * 8 = 56 (bytes per cell in double array)
    movq $56, %r15
    
    # Loop over i from 0 to n-1
    movq $0, %rcx        # i = 0
.Lloop_i:
    # Check i compared to n
    movq -56(%rbp), %rax   # n
    cmpq %rax, %rcx
    jge .Lend_loop
    
    # Initialize minp = DBL_MAX and minc = DBL_MAX
    movabsq $0x7fefffffffffffff, %r8   # DBL_MAX in hex
    movq %r8, -24(%rbp)   # minp
    movq %r8, -32(%rbp)   # minc
    
    # Loop over ii = i-1 to i+1
    leaq -1(%rcx), %rsi    # ii = i-1
.Lloop_ii:
    # Compute address for q[7*(ii+1) + 0] (density)
    leaq 1(%rsi), %rax     # ii+1
    imulq %r15, %rax       # *56
    movq -64(%rbp), %rbx   # q base
    addq %rbx, %rax        # q + offset
    
    # Load density
    movsd (%rax), %xmm1    # density
    
    # Check if r > tiny ? r : tiny
    movsd -16(%rbp), %xmm2 # tiny
    ucomisd %xmm2, %xmm1
    jbe .Luse_tiny
    movsd %xmm1, %xmm3     # use r
    jmp .Ldensity_ready
.Luse_tiny:
    movsd %xmm2, %xmm3
.Ldensity_ready:
    
    # Load pressure
    movsd 32(%rax), %xmm4  # PRES offset = 4*8 = 32
    # Load gamma
    movsd 40(%rax), %xmm5  # GAMC offset = 5*8 = 40
    
    # Compute gamma * pressure
    mulsd %xmm4, %xmm5     # gamma * pressure
    # Divide by r_eff
    divsd %xmm3, %xmm5     # / r_eff
    # sqrt
    sqrtsd %xmm5, %xmm6    # c = sqrt(...)
    
    # Now update minc
    movsd -32(%rbp), %xmm7
    ucomisd %xmm6, %xmm7
    jbe .Lminc_keep
    movsd %xmm6, -32(%rbp)
.Lminc_keep:
    
    # Update minp with pressure
    movsd -24(%rbp), %xmm8
    ucomisd %xmm4, %xmm8
    jbe .Lminp_keep
    movsd %xmm4, -24(%rbp)
.Lminp_keep:
    
    # Next ii
    incq %rsi
    leaq 1(%rcx), %rax     # i+1
    cmpq %rax, %rsi
    jle .Lloop_ii
    
    # Compute divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
    # We'll load VELX offsets: Q(i+1,VELX) = q[7*(i+2)+1]
    # Q(i-1,VELX) = q[7*(i)+1]
    leaq 2(%rcx), %rax     # i+2
    imulq %r15, %rax
    movq -64(%rbp), %rbx
    addq %rbx, %rax
    movsd 8(%rax), %xmm9   # Q(i+1,VELX)
    
    leaq 0(%rcx), %rax     # i (since ii = i-1 means index i)
    imulq %r15, %rax
    movq -64(%rbp), %rbx
    addq %rbx, %rax
    movsd 8(%rax), %xmm10  # Q(i-1,VELX)
    
    subsd %xmm10, %xmm9    # diff
    mulsd .Lhalf(%rip), %xmm9  # * 0.5
    movsd %xmm9, -40(%rbp) # divv
    
    # Compute gradp = 0.5 * (Q(i+1,PRES) - Q(i-1,PRES))
    # Q(i+1,PRES) offset = 4
    leaq 2(%rcx), %rax
    imulq %r15, %rax
    movq -64(%rbp), %rbx
    addq %rbx, %rax
    movsd 32(%rax), %xmm11 # Q(i+1,PRES)
    
    leaq 0(%rcx), %rax
    imulq %r15, %rax
    movq -64(%rbp), %rbx
    addq %rbx, %rax
    movsd 32(%rax), %xmm12 # Q(i-1,PRES)
    
    subsd %xmm12, %xmm11
    mulsd .Lhalf(%rip), %xmm11
    # Take absolute value
    movq %xmm11, %rax
    andq $0x7fffffffffffffff, %rax  # clear sign bit
    movq %rax, %xmm11
    movsd %xmm11, -48(%rbp) # gradp
    
    # Compute 0.5 * minp
    movsd -24(%rbp), %xmm13
    mulsd .Lhalf(%rip), %xmm13
    # Compare gradp >= 0.5*minp
    ucomisd %xmm13, %xmm11
    jb .Lshock_false   # if gradp < 0.5*minp -> false
    
    # Compute -(0.1 * minc) >= divv
    movsd -32(%rbp), %xmm14
    mulsd .Lpoint1(%rip), %xmm14   # 0.1 * minc
    movq $-1, %rax
    movq %rax, %xmm15
    mulsd %xmm15, %xmm14           # - (0.1 * minc)
    # Compare divv <= that
    ucomisd %xmm14, %xmm9    # compares divv vs -0.1*minc
    ja .Lshock_false    # if divv > -0.1*minc -> false
    
    # Both conditions true -> set shock[i] = 1
    movq -72(%rbp), %rax   # shock base
    movq $1, (%rax,%rcx,8)
    jmp .Lnext_i
    
.Lshock_false:
    movq -72(%rbp), %rax
    movq $0, (%rax,%rcx,8)
    
.Lnext_i:
    incq %rcx
    jmp .Lloop_i
    
.Lend_loop:
    
    # Restore locals and epilogue
    movq %rbp, %rsp
    popq %rbp
    popq %rdx
    popq %rsi
    popq %rdi
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    
    .section .rodata
.Lhalf: .double 0.5
.Lpoint1: .double 0.1
    .size spark_shockdetect, .-spark_shockdetect

.globl spark_cfldt

spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx
    # xmm1 = cfl
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rsi, %r12              # r12 = q
    movq %rdi, %r13              # r13 = n
    xorq %rbx, %rbx              # rbx = loop counter (i)
    
    # Compute inv = 1.0 / dx
    movsd .LC0(%rip), %xmm2      # xmm2 = 1.0
    divsd %xmm0, %xmm2           # xmm2 = 1.0 / dx
    
    # maxrate = 0.0
    xorpd %xmm4, %xmm4
    
    # Save cfl for later
    movsd %xmm1, %xmm5
    
.Lloop:
    cmpq %r13, %rbx
    jge .Lloop_end
    
    # Compute offset: c = q + 7*i*8 = q + 56*i
    movq %rbx, %rax
    shlq $3, %rax                # rax = i * 8
    movq %rax, %rcx
    shlq $2, %rcx                # rcx = i * 32
    addq %rcx, %rax              # rax = i * 8 + i * 32 = i * 40 ... wait
    
    # Better: 7*i*8 = 56*i
    movq %rbx, %rax
    imulq $56, %rax
    addq %r12, %rax              # rax = &q[7*i]
    
    # Load u = c[VELX] at offset 8
    movsd 8(%rax), %xmm6
    
    # Compute |u|
    movsd %xmm6, %xmm7
    movsd .LC1(%rip), %xmm3      # xmm3 = -0.0 (bit pattern)
    andpd %xmm3, %xmm7           # xmm7 = sign bit of u
    xorpd %xmm7, %xmm6           # xmm6 = |u| (abs)
    
    # Load gamma at offset 40
    movsd 40(%rax), %xmm7
    
    # Load pressure at offset 32
    movsd 32(%rax), %xmm8
    
    # Load density at offset 0
    movsd 0(%rax), %xmm9
    
    # Compute sqrt(gamma * pressure / density)
    movsd %xmm7, %xmm10         # xmm10 = gamma
    mulsd %xmm8, %xmm10         # xmm10 *= pressure
    divsd %xmm9, %xmm10         # xmm10 /= density
    sqrtsd %xmm10, %xmm10       # xmm10 = sqrt(...)
    
    # rate = (|u| + sqrt(...)) * inv
    addsd %xmm10, %xmm6         # xmm6 = |u| + sqrt(...)
    mulsd %xmm2, %xmm6          # xmm6 = rate
    
    # if (rate > maxrate) maxrate = rate
    comisd %xmm4, %xmm6
    jbe .Lskip_update
    movsd %xmm6, %xmm4
.Lskip_update:
    
    incq %rbx
    jmp .Lloop
    
.Lloop_end:
    # if (maxrate != 0.0) return cfl / maxrate; else return DBL_MAX
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm4
    jne .Lreturn_div
    
    movsd .LC2(%rip), %xmm0      # Load DBL_MAX
    jmp .Lreturn
    
.Lreturn_div:
    movsd %xmm5, %xmm0           # xmm0 = cfl
    divsd %xmm4, %xmm0           # xmm0 /= maxrate
    
.Lreturn:
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.LC0:
    .double 1.0
.LC1:
    .double -0.0
.LC2:
    .double 0x7fefffffffffffff

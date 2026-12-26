.globl gesummv
.text

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    
    # movsldup not needed; we keep original alpha/beta in xmm0/xmm1
    
    # Compute number of vector iterations: n & -4
    movq %rdi, %rax
    andq $-4, %rax     # rax = n rounded down to multiple of 4
    
    # Compute row stride in bytes: 8 * n
    leaq (, %rdi, 8), %r11  # r11 = 8*n
    
    # Initialize row index
    xorq %r10, %r10    # i = 0
    
.Lrow_loop:
    cmp %rdi, %r10
    jge .Ldone
    
    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A-accumulator
    vxorpd %ymm3, %ymm3, %ymm3   # B-accumulator
    
    # Set up vector loop
    xorq %rcx, %rcx    # Actually, we need rcx for tmp pointer; use r12 instead
    # Wait - we need to preserve rcx pointer. Let's use r12 for column counter.
    xorq %r12, %r12    # j = 0
    
    cmpq %rax, %r12
    jge .Lscalar_part
    
.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r12, 8), %ymm4
    # ymm4 = x[j], x[j+1], x[j+2], x[j+3]
    
    # A row: A[i*n + j..j+3]
    vmovupd (%rsi, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    # B row: B[i*n + j..j+3]
    vmovupd (%rdx, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    
    addq $4, %r12
    cmpq %rax, %r12
    jl .Lvector_loop
    
.Lscalar_part:
    # Reduce ymm2 (A-acc) and ymm3 (B-acc) to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum of A row
    
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # xmm3[0] = sum of B row
    
    # Scalar remainder loop
    cmpq %rdi, %r12
    jge .Lstore
    
.Lscalar_loop:
    # A[i*n + j]
    movq %rsi, %rax
    addq %r12, %rax
    vmovsd (%rax, %r12, 8), %xmm4
    # Actually simpler: just load from (rsi + r12*8)
    vmovsd (%rsi, %r12, 8), %xmm4
    vmulsd (%r8, %r12, 8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
    # B[i*n + j]
    vmovsd (%rdx, %r12, 8), %xmm5
    vmulsd (%r8, %r12, 8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    
    incq %r12
    cmpq %rdi, %r12
    jl .Lscalar_loop
    
.Lstore:
    # tmp[i] = A-sum
    movq %rcx, %rax
    leaq (%rax, %r10, 8), %rax
    vmovsd %xmm2, (%rax)
    
    # y[i] = alpha * A-sum + beta * B-sum
    vmovsd %xmm2, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4   # alpha * A-sum
    vmovsd %xmm3, %xmm5
    vmulsd %xmm1, %xmm5, %xmm5   # beta * B-sum
    vaddsd %xmm5, %xmm4, %xmm4
    leaq (%r9, %r10, 8), %rax
    vmovsd %xmm4, (%rax)
    
    # Advance row pointers by 8*n
    addq %r11, %rsi
    addq %r11, %rdx
    
    # Next row
    incq %r10
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    ret

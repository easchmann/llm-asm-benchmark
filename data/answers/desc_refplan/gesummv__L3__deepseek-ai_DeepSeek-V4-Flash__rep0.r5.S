.globl gesummv
.text

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    
    # Save r12 (callee-saved) - we'll use it for column index j
    pushq %r12
    
    # Compute number of vector iterations: n & -4
    movq %rdi, %rax
    andq $-4, %rax     # rax = n rounded down to multiple of 4
    
    # Compute row stride in bytes: 8 * n
    leaq (, %rdi, 8), %r11  # r11 = 8*n
    
    # Initialize row index i = 0 in r10
    xorq %r10, %r10
    
.Lrow_loop:
    cmp %rdi, %r10
    jge .Ldone
    
    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A-accumulator
    vxorpd %ymm3, %ymm3, %ymm3   # B-accumulator
    
    # Set up vector loop: j = 0 in r12
    xorq %r12, %r12
    
    cmpq %rax, %r12
    jge .Lscalar_part
    
.Lvector_loop:
    # Load x[j..j+3]
    vmovupd (%r8, %r12, 8), %ymm4
    # ymm4 = x[j], x[j+1], x[j+2], x[j+3]
    
    # A row: A[i*n + j..j+3] -> use rsi which points to current A row
    vmovupd (%rsi, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    # B row: B[i*n + j..j+3] -> use rdx which points to current B row
    vmovupd (%rdx, %r12, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    
    addq $4, %r12
    cmpq %rax, %r12
    jl .Lvector_loop
    
.Lscalar_part:
    # Reduce ymm2 (A-acc) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum of A row
    
    # Reduce ymm3 (B-acc) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # xmm3[0] = sum of B row
    
    # Scalar remainder loop: while j < n
    cmpq %rdi, %r12
    jge .Lstore
    
.Lscalar_loop:
    # A[i*n + j]
    movsd (%rsi, %r12, 8), %xmm4
    movsd (%r8, %r12, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # B[i*n + j]
    movsd (%rdx, %r12, 8), %xmm5
    movsd (%r8, %r12, 8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r12
    cmpq %rdi, %r12
    jl .Lscalar_loop
    
.Lstore:
    # tmp[i] = A-sum (store at tmp + 8*i)
    movsd %xmm2, (%rcx, %r10, 8)
    
    # y[i] = alpha * A-sum + beta * B-sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4   # alpha * A-sum
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5   # beta * B-sum
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r9, %r10, 8)
    
    # Advance row pointers by stride (8*n)
    addq %r11, %rsi
    addq %r11, %rdx
    
    # Next row
    incq %r10
    jmp .Lrow_loop
    
.Ldone:
    # Restore r12
    popq %r12
    vzeroupper
    ret

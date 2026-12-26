.section .text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Copy arguments to callee-saved registers
    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # m
    movq %rdx, %r12          # C
    movq %rcx, %r13          # A
    
    # Store original n and m for loop bounds
    movq %rbp, %r14          # n (original count)
    movq %rbx, %r15          # m (original count)
    
    # Broadcast alpha and beta for vector use
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm9   # ymm9 = [beta, beta, beta, beta]
    
    # Prepare scalar alpha, beta
    vmovapd %xmm0, %xmm10
    vmovapd %xmm1, %xmm11
    
    # Compute strides
    movq %r14, %rax          # n
    shlq $3, %rax            # n*8 (C row stride)
    movq %rax, %rbp          # save C row stride
    movq %r15, %rax          # m
    shlq $3, %rax            # m*8 (A row stride)
    movq %rax, %rbx          # save A row stride
    
    # Outer loop: for i in 0..n-1
    xorq %r8, %r8            # i = 0 (element index)
.Louter_loop:
    cmpq %r14, %r8           # i < n?
    jge .Ldone
    
    # Compute rowAi = A + i*m*8
    movq %r8, %rax
    imulq %rbx, %rax         # i*m*8
    leaq (%r13,%rax), %rcx   # rowAi = A + i*m*8
    
    # Compute rowC = C + i*n*8
    movq %r8, %rax
    imulq %rbp, %rax         # i*n*8
    leaq (%r12,%rax), %r9    # rowC = C + i*n*8
    
    # Inner loop: for j in 0..i
    xorq %r10, %r10          # j = 0 (element index)
.Linner_loop:
    cmpq %r8, %r10           # j <= i?
    jg .Lnext_i
    
    # Compute rowAj = A + j*m*8
    movq %r10, %rax
    imulq %rbx, %rax         # j*m*8
    leaq (%r13,%rax), %r11   # rowAj = A + j*m*8
    
    # Compute C_ij address: rowC + j*8
    leaq (%r9,%r10,8), %rdx  # &C[i][j]
    
    # Initialize sum vector to zero
    vxorpd %ymm0, %ymm0, %ymm0   # vector sum = 0
    vxorpd %xmm1, %xmm1, %xmm1   # scalar sum = 0
    
    # Vector dot product loop: process 4 doubles at a time
    movq $0, %rsi            # k = 0 (element index)
    movq %r15, %rax          # m (count)
    leaq -3(%rax), %rdi      # m-3 (vector loop upper bound)
    
    # Vector loop condition: k <= m-4
    cmpq %rdi, %rsi
    jg .Lvector_done
    
.Lvector_loop:
    # Load A[i][k..k+3] and A[j][k..k+3]
    vmovupd (%rcx,%rsi,8), %ymm2    # A[i][k..k+3]
    vmovupd (%r11,%rsi,8), %ymm3    # A[j][k..k+3]
    
    # FMA: sum += A[i][k] * A[j][k]
    vfmadd231pd %ymm3, %ymm2, %ymm0
    
    addq $4, %rsi           # k += 4
    cmpq %rdi, %rsi
    jle .Lvector_loop
    
.Lvector_done:
    # Reduce vector sum to scalar
    vextractf128 $1, %ymm0, %xmm4   # high 128 bits
    vaddpd %xmm4, %xmm0, %xmm0      # combine high+low
    vmovapd %xmm0, %xmm5            # copy for horizontal add
    vunpckhpd %xmm5, %xmm0, %xmm4   # get high 64 bits
    vaddsd %xmm4, %xmm0, %xmm1      # scalar sum in xmm1 (low 64 bits of result)
    
    # Scalar remainder: handle remaining k (0 to 3 elements)
.Lscalar_loop:
    cmpq %r15, %rsi         # k < m?
    jge .Lscalar_done
    
    vmovsd (%rcx,%rsi,8), %xmm2   # A[i][k]
    vmovsd (%r11,%rsi,8), %xmm3   # A[j][k]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1    # scalar_sum += A[i][k]*A[j][k]
    
    incq %rsi
    jmp .Lscalar_loop
    
.Lscalar_done:
    # Compute total = alpha * sum + beta * C[i][j]
    vmulsd %xmm10, %xmm1, %xmm1   # alpha * sum
    
    # Load C[i][j]
    vmovsd (%rdx), %xmm2
    vmulsd %xmm11, %xmm2, %xmm2   # beta * C[i][j]
    vaddsd %xmm1, %xmm2, %xmm2    # total
    
    # Store result back to C[i][j]
    vmovsd %xmm2, (%rdx)
    
    # Increment j
    incq %r10               # j++
    jmp .Linner_loop
    
.Lnext_i:
    # Increment i
    incq %r8                # i++
    jmp .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

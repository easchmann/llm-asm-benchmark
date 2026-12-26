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
    
    # Compute strides
    shlq $3, %rbp            # n*8 (row stride of C)
    shlq $3, %rbx            # m*8 (row stride of A)
    
    # Broadcast alpha and beta for vector use
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm9   # ymm9 = [beta, beta, beta, beta]
    
    # Prepare scalar alpha, beta in xmm10, xmm11
    vmovapd %xmm0, %xmm10
    vmovapd %xmm1, %xmm11
    
    # Outer loop: for i in 0..n-1
    xorq %r8, %r8            # i = 0
.Louter_loop:
    cmpq %rbp, %r8           # compare i with n*8 (using i*8 vs n*8 for stride)
    jge .Ldone
    
    # Compute rowAi = A + i*m*8
    movq %r8, %r9            # i*8
    shrq $3, %r9            # i
    imulq %rbx, %r9         # i*m*8
    leaq (%r13,%r9), %r14   # rowAi = A + i*m*8
    
    # Compute rowC = C + i*n*8
    movq %r8, %r9
    leaq (%r12,%r9), %r15   # rowC = C + i*n*8 (r8 is already i*8)
    
    # Inner loop: for j in 0..i
    xorq %r10, %r10          # j = 0 (as byte offset)
.Linner_loop:
    cmpq %r8, %r10           # compare j*8 with i*8
    jg .Lnext_i
    
    # Compute rowAj = A + j*m*8
    movq %r10, %r11
    shrq $3, %r11            # j
    imulq %rbx, %r11         # j*m*8
    leaq (%r13,%r11), %r11   # rowAj = A + j*m*8
    
    # Compute C_ij address: rowC + j*8
    leaq (%r15,%r10), %rcx   # &C[i][j]
    
    # Initialize sum vector to zero
    vxorpd %ymm0, %ymm0, %ymm0   # vector sum = 0
    vxorpd %xmm1, %xmm1, %xmm1   # scalar sum = 0
    
    # Vector dot product loop: process 4 doubles at a time
    movq $0, %rax            # k = 0 (element index)
    movq %rbx, %rsi          # m*8 (byte stride)
    shrq $3, %rsi            # m (count)
    movq %rsi, %rdi          # save m for remainder
    
    # Vector loop condition: k+3 < m
    leaq -3(%rdi), %rsi      # m-3
    cmpq %rsi, %rax
    jge .Lvector_done
    
.Lvector_loop:
    # Load A[i][k..k+3] and A[j][k..k+3]
    vmovupd (%r14,%rax,8), %ymm2    # A[i][k..k+3]
    vmovupd (%r11,%rax,8), %ymm3    # A[j][k..k+3]
    
    # FMA: sum += A[i][k] * A[j][k]
    vfmadd231pd %ymm3, %ymm2, %ymm0
    
    addq $4, %rax           # k += 4
    cmpq %rsi, %rax
    jl .Lvector_loop
    
.Lvector_done:
    # Reduce vector sum to scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %xmm0, %xmm1    # scalar sum in xmm1
    
    # Scalar remainder: handle remaining k (0 to 3 elements)
    movq %rdi, %rsi         # m
.Lscalar_loop:
    cmpq %rsi, %rax
    jge .Lscalar_done
    
    vmovsd (%r14,%rax,8), %xmm2   # A[i][k]
    vmovsd (%r11,%rax,8), %xmm3   # A[j][k]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1    # scalar_sum += A[i][k]*A[j][k]
    
    incq %rax
    jmp .Lscalar_loop
    
.Lscalar_done:
    # Compute total = alpha * sum + beta * C[i][j]
    vmulsd %xmm10, %xmm1, %xmm1   # alpha * sum
    
    # Load C[i][j]
    vmovsd (%rcx), %xmm2
    vmulsd %xmm11, %xmm2, %xmm2   # beta * C[i][j]
    vaddsd %xmm1, %xmm2, %xmm2    # total
    
    # Store result back to C[i][j]
    vmovsd %xmm2, (%rcx)
    
    # Increment j
    addq $8, %r10           # j*8 += 8
    jmp .Linner_loop
    
.Lnext_i:
    # Increment i
    addq $8, %r8            # i*8 += 8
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

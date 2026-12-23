.section .text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, 
#           double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save n and m in callee-saved registers
    movq %rdi, %r15        # r15 = n
    movq %rsi, %r14        # r14 = m
    
    # Save alpha and beta
    vmovsd %xmm0, %xmm8    # xmm8 = alpha
    vmovsd %xmm1, %xmm9    # xmm9 = beta
    
    # Keep C in rdx and A in rcx
    
    # Precompute strides
    leaq (,%r15,8), %r13   # r13 = n * 8 (C row stride)
    leaq (,%r14,8), %r12   # r12 = m * 8 (A row stride)
    
    # Outer loop over i = 0 to n-1
    xorq %rbx, %rbx        # rbx = i = 0
.Louter_loop:
    cmpq %r15, %rbx        # if i >= n, exit
    jge .Ldone
    
    # Compute C_i_base = C + i*n*8
    movq %rdx, %r10        # r10 = C base
    movq %rbx, %r9         # r9 = i
    imulq %r13, %r9        # i*n*8
    addq %r9, %r10         # r10 = C + i*n*8
    movq %r10, %r11        # r11 = C_i_base
    
    # Compute A_i_base = A + i*m*8
    movq %rcx, %r10        # r10 = A base
    movq %rbx, %r9         # r9 = i
    imulq %r12, %r9        # i*m*8
    addq %r9, %r10         # r10 = A + i*m*8
    
    # Inner loop over j = 0 to i
    xorq %rdi, %rdi        # rdi = j = 0
.Linner_loop:
    cmpq %rbx, %rdi        # if j > i, exit
    jg .Lnext_row
    
    # Compute C[i][j] address: C_i_base + j*8
    movq %r11, %r8         # r8 = C_i_base
    movq %rdi, %rsi        # rsi = j
    shlq $3, %rsi          # j*8
    addq %rsi, %r8         # r8 = C + (i*n + j)*8
    
    # Compute A_j_base = A + j*m*8
    movq %rcx, %r9         # r9 = A base
    movq %rdi, %rsi        # rsi = j
    imulq %r12, %rsi       # j*m*8
    addq %rsi, %r9         # r9 = A + j*m*8
    
    # Initialize sum accumulator to 0 (vector)
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Dot product loop over k
    xorq %r13, %r13        # k = 0
    
    # Vector loop (4 doubles at a time)
.Ldot_loop:
    movq %r14, %rax        # rax = m
    subq %r13, %rax        # m - k
    cmpq $4, %rax
    jl .Ldot_remainder
    
    # Load A[i][k..k+3] and A[j][k..k+3]
    vmovupd (%r10,%r13,8), %ymm1   # A[i] + k*8
    vmovupd (%r9,%r13,8), %ymm2    # A[j] + k*8
    vmulpd %ymm2, %ymm1, %ymm3     # product
    vaddpd %ymm3, %ymm0, %ymm0     # accumulate
    addq $4, %r13
    jmp .Ldot_loop
    
.Ldot_remainder:
    # Handle remaining elements (k to m-1)
    # Use vector accumulator still, but handle 1-3 elements scalar
    movq %r14, %rax
    cmpq %r13, %rax
    jle .Ldot_done
    
    # Load scalar values and add to vector accumulator
    movsd (%r10,%r13,8), %xmm1
    movsd (%r9,%r13,8), %xmm2
    mulsd %xmm2, %xmm1
    # Add to lower element of ymm0
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r13
    jmp .Ldot_remainder
    
.Ldot_done:
    # Reduce vector sum to scalar
    # First, horizontally add all 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [a0+a2+a1+a3, ...]
    
    # Scale by alpha
    vmulsd %xmm8, %xmm0, %xmm0
    
    # Load C[i][j], scale by beta, add sum, store
    movsd (%r8), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    
    # Increment j
    incq %rdi
    jmp .Linner_loop
    
.Lnext_row:
    # Increment i
    incq %rbx
    jmp .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

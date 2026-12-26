.text
.globl gemm

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save constants
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = C base
    movq %r8, %r14         # r14 = A base
    movq %r9, %r15         # r15 = B base
    
    # Save alpha and beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9
    
    # Outer loop over i
    xorq %rbx, %rbx        # i = 0
.Li_loop:
    cmpq %r10, %rbx
    jge .Ldone
    
    # Compute C_row_i = C + i*nj*8
    movq %r13, %rax
    movq %rbx, %rcx
    imulq %r11, %rcx       # i*nj
    leaq (%rax,%rcx,8), %rdi   # rdi = C_row_i
    
    # Compute A_row_i = A + i*nk*8
    movq %r14, %rax
    movq %rbx, %rcx
    imulq %r12, %rcx       # i*nk
    leaq (%rax,%rcx,8), %rsi   # rsi = A_row_i
    
    # Middle loop over j - use r9 for j counter
    xorq %r9, %r9          # j = 0
.Lj_loop:
    cmpq %r11, %r9
    jge .Lnext_i
    
    # Check if at least 4 columns left
    movq %r11, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl .Lscalar_tail
    
    # Vectorized 4-wide compute
    vxorpd %ymm0, %ymm0, %ymm0    # acc = 0
    
    # Setup inner k loop
    xorq %r8, %r8          # k = 0
    movq %rsi, %rax        # A_ptr = A_row_i
    # B_ptr = B + k*nj*8 + j*8, start at k=0
    movq %r15, %rcx        # B base
    movq %r8, %rdx
    imulq %r11, %rdx       # k*nj (k=0 -> 0)
    addq %r9, %rdx         # + j
    leaq (%rcx,%rdx,8), %rdx   # rdx = B_ptr
    
.Lk_vec:
    cmpq %r12, %r8
    jge .Lend_k_vec
    
    # Broadcast A[i][k]
    vbroadcastsd (%rax), %ymm1
    # Load B[k][j..j+3]
    vmovupd (%rdx), %ymm2
    # Multiply and add: acc += A[i][k] * B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    # Advance pointers
    addq $8, %rax          # A_ptr += 1 double
    addq %r11, %rdx        # B_ptr += nj doubles
    incq %r8
    jmp .Lk_vec
    
.Lend_k_vec:
    # Apply alpha and beta: C[i][j..j+3] = alpha*acc + beta*C[i][j..j+3]
    vmovupd (%rdi), %ymm4   # C[i][j..j+3]
    vmulpd %ymm8, %ymm0, %ymm5   # alpha * acc
    vmulpd %ymm9, %ymm4, %ymm4   # beta * C
    vaddpd %ymm5, %ymm4, %ymm4   # alpha*acc + beta*C
    vmovupd %ymm4, (%rdi)        # store back
    
    # Update C_row_i pointer for next j
    addq $32, %rdi         # C_row_i += 4 doubles
    addq $4, %r9           # j += 4
    jmp .Lj_loop
    
.Lscalar_tail:
    # Handle remaining columns (tail < 4)
    movq %r9, %rcx         # j = current j
    
.Lscalar_j:
    cmpq %r11, %rcx
    jge .Lnext_i
    
    # compute scalar sum = 0
    xorpd %xmm0, %xmm0
    xorq %r8, %r8          # k = 0
    movq %rsi, %rax        # A_ptr = A_row_i
    # B_ptr = B + k*nj*8 + j*8, start at k=0
    movq %r15, %rdx
    movq %r8, %r9
    imulq %r11, %r9
    addq %rcx, %r9
    leaq (%rdx,%r9,8), %rdx
    
.Lk_scalar:
    cmpq %r12, %r8
    jge .Lend_scalar_k
    movsd (%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %r11, %rdx
    incq %r8
    jmp .Lk_scalar
    
.Lend_scalar_k:
    # C[i][j] = alpha*sum + beta*C[i][j]
    movsd (%rdi), %xmm1    # C[i][j]
    mulsd %xmm9, %xmm1     # beta * C
    mulsd %xmm8, %xmm0     # alpha * sum
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    
    # next j
    addq $8, %rdi
    incq %rcx
    jmp .Lscalar_j
    
.Lnext_i:
    incq %rbx
    jmp .Li_loop
    
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm

.globl gemver
.text

# Function signature:
# void gemver(long n, double alpha, double beta, 
#             double *A, const double *u1, const double *v1, 
#             const double *u2, const double *v2, 
#             double *w, double *x, const double *y, const double *z)
#
# Register usage (System V x86-64):
# %rdi = n
# %xmm0 = alpha
# %xmm1 = beta
# %rsi = A
# %rdx = u1
# %rcx = v1
# %r8  = u2
# %r9  = v2
# 16(%rsp) = w
# 24(%rsp) = x
# 32(%rsp) = y
# 40(%rsp) = z

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes (after push)

    # Save register arguments that are clobbered
    movq %rdi, %r14        # n
    movsd %xmm0, %xmm14    # alpha
    movsd %xmm1, %xmm15    # beta
    movq %rsi, %r12        # A
    movq %rdx, %r13        # u1
    movq %rcx, %rbx        # v1
    movq %r8, %r15         # u2
    movq %r9, %r11         # v2

    # Load extra stack arguments
    movq 16(%rbp), %r10    # w
    movq 24(%rbp), %r9     # x
    movq 32(%rbp), %r8     # y
    movq 40(%rbp), %rdx    # z

    # Check for small n to decide if scalar or vector loop
    cmpq $4, %r14
    jl  scalar_loops

    # ---- Vectorized path (n >= 4) ----
    # Step 1: A += u1 * v1^T + u2 * v2^T  (outer products)
    xorl %eax, %eax        # i = 0
outer_i_loop:
    cmpq %rax, %r14
    jge outer_done
    # Load row i of A: pointer = A + i*n
    movq %r12, %rsi        # A
    movq %rax, %rcx
    imulq %r14, %rcx       # i*n
    leaq (%rsi,%rcx,8), %rsi   # A + i*n*8 (double)
    
    # Load u1[i] and u2[i]
    leaq (%r13,%rax,8), %rdi   # u1 + i
    movsd (%rdi), %xmm2        # u1[i]
    leaq (%r15,%rax,8), %rdi   # u2 + i
    movsd (%rdi), %xmm3        # u2[i]
    
    # Broadcast u1[i] and u2[i]
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5
    
    xorl %ebx, %ebx        # j = 0
inner_j_loop:
    cmpq %rbx, %r14
    jge inner_done
    
    # Load v1[j], v2[j]
    movsd (%rcx,%rbx,8), %xmm6   # v1[j] (note: rcx = v1 base)
    movsd (%r8,%rbx,8), %xmm7    # v2[j] (note: r8 = v2 base)
    
    vbroadcastsd %xmm6, %ymm6
    vbroadcastsd %xmm7, %ymm7
    
    # Load 4 elements of A row
    vmovupd (%rsi,%rbx,8), %ymm8
    
    # Compute contribution
    vmulpd %ymm4, %ymm6, %ymm9   # u1[i]*v1[j]
    vmulpd %ymm5, %ymm7, %ymm10  # u2[i]*v2[j]
    vaddpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm10, %ymm8, %ymm8
    
    vmovupd %ymm8, (%rsi,%rbx,8)
    
    addq $4, %rbx
    jmp inner_j_loop
inner_done:
    incq %rax
    jmp outer_i_loop
outer_done:

    # Step 2: Compute A^T * y, scaled by beta, add to x; then add z
    # x = beta * (A^T * y) + z  (then later add alpha terms)
    # We'll compute temp vector t = A^T * y (full)
    # Then update x accordingly, and also save for later use
    
    # Allocate space for temp vector t of n doubles
    movq %r14, %rax
    imulq $8, %rax
    subq %rax, %rsp           # allocate t (on stack)
    movq %rsp, %rdi           # t pointer
    
    # t = A^T * y
    xorl %eax, %eax
t_i_loop:
    cmpq %rax, %r14
    jge t_done
    vxorpd %ymm0, %ymm0, %ymm0  # sum = 0
    xorl %ecx, %ecx
t_j_loop:
    cmpq %rcx, %r14
    jge t_j_done
    # t[i] += A[j*n + i] * y[j]
    movq %r12, %r8
    movq %rcx, %rdx
    imulq %r14, %rdx
    addq %rax, %rdx
    movsd (%r8,%rdx,8), %xmm2    # A[j*n+i]
    movsd (%r9,%rcx,8), %xmm3    # y[j]
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq %rcx
    jmp t_j_loop
t_j_done:
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp t_i_loop
t_done:
    
    # Now x = beta * t + z
    xorl %eax, %eax
x_loop:
    cmpq %rax, %r14
    jge x_done
    movsd (%r9,%rax,8), %xmm0    # t[i]
    vmulsd %xmm15, %xmm0, %xmm0  # beta * t[i]
    movsd (%rdx,%rax,8), %xmm1   # z[i]
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax,8)    # x[i] = beta*t + z
    incq %rax
    jmp x_loop
x_done:
    
    # Step 3: w = alpha * A * x_new + w
    # Note: we need updated x, use existing x array (now updated)
    xorl %eax, %eax
w_i_loop:
    cmpq %rax, %r14
    jge w_done
    vxorpd %ymm0, %ymm0, %ymm0  # sum = 0
    xorl %ecx, %ecx
w_j_loop:
    cmpq %rcx, %r14
    jge w_j_done
    # w[i] += A[i*n+j] * x[j]
    movq %r12, %r8
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    movsd (%r8,%rdx,8), %xmm2    # A[i*n+j]
    movsd (%r9,%rcx,8), %xmm3    # x[j]
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq %rcx
    jmp w_j_loop
w_j_done:
    # w[i] = alpha * sum + w[i]
    movsd %xmm0, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1   # alpha * sum
    movsd (%r10,%rax,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp w_i_loop
w_done:
    
    # Restore stack
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

scalar_loops:
    # ---- Scalar path (n < 4) ----
    # Same steps but without vectorization
    # Step 1: A += u1*v1^T + u2*v2^T
    xorl %eax, %eax
s_outer_i:
    cmpq %rax, %r14
    jge s_outer_done
    movq %r12, %rsi
    movq %rax, %rcx
    imulq %r14, %rcx
    leaq (%rsi,%rcx,8), %rsi
    movsd (%r13,%rax,8), %xmm2
    movsd (%r15,%rax,8), %xmm3
    xorl %ebx, %ebx
s_inner_j:
    cmpq %rbx, %r14
    jge s_inner_done
    movsd (%rcx,%rbx,8), %xmm6
    movsd (%r8,%rbx,8), %xmm7
    movsd (%rsi,%rbx,8), %xmm8
    vfmadd231sd %xmm2, %xmm6, %xmm8
    vfmadd231sd %xmm3, %xmm7, %xmm8
    movsd %xmm8, (%rsi,%rbx,8)
    incq %rbx
    jmp s_inner_j
s_inner_done:
    incq %rax
    jmp s_outer_i
s_outer_done:
    
    # Step 2 & 3: scalar versions (simplified)
    # We'll reuse the vector path's logic, just with scalar loops
    # (for simplicity, jump to vector implementation's tail)
    # Actually, handle scalar tail here by reusing code with n<4
  
    # Allocate temp t
    movq %r14, %rax
    imulq $8, %rax
    subq %rax, %rsp
    movq %rsp, %rdi
    xorl %eax, %eax
s_t_i:
    cmpq %rax, %r14
    jge s_t_done
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx
s_t_j:
    cmpq %rcx, %r14
    jge s_t_j_done
    movq %r12, %r8
    movq %rcx, %rdx
    imulq %r14, %rdx
    addq %rax, %rdx
    movsd (%r8,%rdx,8), %xmm2
    movsd (%r9,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq %rcx
    jmp s_t_j
s_t_j_done:
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp s_t_i
s_t_done:
    
    # x = beta*t + z
    xorl %eax, %eax
s_x_loop:
    cmpq %rax, %r14
    jge s_x_done
    movsd (%r9,%rax,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    movsd (%rdx,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    incq %rax
    jmp s_x_loop
s_x_done:
    
    # w = alpha*A*x + w
    xorl %eax, %eax
s_w_i:
    cmpq %rax, %r14
    jge s_w_done
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx
s_w_j:
    cmpq %rcx, %r14
    jge s_w_j_done
    movq %r12, %r8
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    movsd (%r8,%rdx,8), %xmm2
    movsd (%r9,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    incq %rcx
    jmp s_w_j
s_w_j_done:
    vmulsd %xmm14, %xmm0, %xmm1
    movsd (%r10,%rax,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp s_w_i
s_w_done:
    
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

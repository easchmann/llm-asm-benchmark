.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    
    # Preserve callee-saved registers
    pushq %rbx
    pushq %r12
    
    # r12 = n & -4 (largest multiple of 4 <= n)
    movq %rsi, %r12
    andq $-4, %r12
    
    # r9 = i (row index for B/A)
    xorq %r9, %r9
    
    # ymm0 = alpha broadcast
    vbroadcastsd (%xmm0), %ymm0
    
.Lrow_loop:
    # Check if i < m
    cmpq %r9, %rdi
    jge .Ldone
    
    # r8 = pointer to row i of B (B + i*n*8)
    # Compute B + 8*n*i
    movq %rsi, %rax
    imulq %r9, %rax
    leaq (%rcx, %rax, 8), %r8  # r8 = B + 8*n*i
    
    # k loop: for k from i+1 to m-1
    movq %r9, %r11
    addq $1, %r11           # r11 = k = i+1
    
.Lk_loop:
    cmpq %r11, %rdi
    jge .Lend_k_loop
    
    # r10 = pointer to row k of B (B + 8*n*k)
    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%rcx, %rax, 8), %r10  # r10 = B + 8*n*k
    
    # Load A[k*m + i]
    # A is row-major, m columns
    # Index = k*m + i
    movq %r11, %rax
    imulq %rdi, %rax        # rax = k*m
    addq %r9, %rax          # rax = k*m + i
    leaq (%rdx, %rax, 8), %rax  # rax = &A[k*m + i]
    
    # Broadcast A[k*m+i] to ymm2
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # Vector part: process 4 doubles at a time
    # j from 0 to r12-1 step 4
    xorq %rbx, %rbx
    
.Lvec_inner:
    cmpq %rbx, %r12
    jge .Lscalar_inner
    
    # Compute offset = rbx * 8
    movq %rbx, %rax
    salq $3, %rax           # rax = rbx * 8
    
    # Load B[i][rbx..rbx+3]
    vmovupd (%r8, %rax), %ymm3
    # Load B[k][rbx..rbx+3]
    vmovupd (%r10, %rax), %ymm4
    
    # ymm3 = B[i][rbx..rbx+3] + ymm2 * B[k][rbx..rbx+3]
    vmulpd %ymm4, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rax)
    
    addq $4, %rbx
    jmp .Lvec_inner
    
.Lscalar_inner:
    # Scalar part: j from r12 to n-1
    cmpq %rbx, %rsi
    jge .Lend_k_loop_body
    
    # Compute offset = rbx * 8
    movq %rbx, %rax
    salq $3, %rax           # rax = rbx * 8
    
    # Load B[i][rbx]
    vmovsd (%r8, %rax), %xmm3
    
    # Load B[k][rbx]
    vmovsd (%r10, %rax), %xmm4
    
    # xmm3 += A[k][i] * B[k][rbx]
    vmulpd %xmm4, %xmm2, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8, %rax)
    
    addq $1, %rbx
    cmpq %rbx, %rsi
    jl .Lscalar_inner
    
.Lend_k_loop_body:
    # Advance k
    addq $1, %r11
    jmp .Lk_loop
    
.Lend_k_loop:
    # Scale row i by alpha
    # Vector part
    xorq %rbx, %rbx
    
.Lscale_vec:
    cmpq %rbx, %r12
    jge .Lscale_scalar
    
    # Compute offset = rbx * 8
    movq %rbx, %rax
    salq $3, %rax           # rax = rbx * 8
    
    vmovupd (%r8, %rax), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rax)
    
    addq $4, %rbx
    jmp .Lscale_vec
    
.Lscale_scalar:
    cmpq %rbx, %rsi
    jge .Lnext_row
    
    # Compute offset = rbx * 8
    movq %rbx, %rax
    salq $3, %rax           # rax = rbx * 8
    
    vmovsd (%r8, %rax), %xmm3
    vmulpd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8, %rax)
    
    addq $1, %rbx
    cmpq %rbx, %rsi
    jl .Lscale_scalar
    
.Lnext_row:
    addq $1, %r9
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
    
.size trmm, .-trmm

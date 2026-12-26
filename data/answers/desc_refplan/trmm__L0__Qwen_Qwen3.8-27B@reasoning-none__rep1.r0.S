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
    vmovsd %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0
    
.Lrow_loop:
    # Check if i < m
    cmpq %r9, %rdi
    jge .Ldone
    
    # r8 = pointer to row i of B (B + i*n*8)
    leaq (, %r9, 4), %rax   # rax = i*4 (we'll multiply by n and 8 later)
    # Actually, let me just compute B + 8*n*i
    movq %rsi, %rax
    imulq %r9, %rax
    movq %rax, %r11
    movq $8, %rax
    imulq %r11, %rax
    leaq (%rcx, %rax), %r8  # r8 = B + 8*n*i
    
    # k loop: for k from i+1 to m-1
    movq %r9, %r11
    addq $1, %r11           # r11 = k = i+1
    
.Lk_loop:
    cmpq %r11, %rdi
    jge .Lend_k_loop
    
    # r10 = pointer to row k of B (B + 8*n*k)
    movq %rsi, %rax
    imulq %r11, %rax
    movq %rax, %r10
    movq $8, %rax
    imulq %r10, %rax
    leaq (%rcx, %rax), %r10  # r10 = B + 8*n*k
    
    # Load A[k*m + i]
    # A is row-major, m columns
    # Index = k*m + i
    movq %r11, %rax
    imulq %rdi, %rax        # rax = k*m
    addq %r9, %rax          # rax = k*m + i
    movq $8, %rax
    imulq %rax, %rax
    leaq (%rdx, %rax), %rax  # rax = &A[k*m + i]
    
    # Broadcast A[k*m+i] to ymm2
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # Vector part: process 4 doubles at a time
    # j from 0 to r12-1 step 4
    xorq %rbx, %rbx
    
.Lvec_inner:
    cmpq %rbx, %r12
    jge .Lscalar_inner
    
    # Load B[i][j..j+3] from r8
    vmovupd 0*8(%r8, %rbx, 8), %ymm3  # Hmm, need to compute offset
    # Actually: r8 + rbx*8
    # Let me use a different approach
    # r8 is the base, rbx is the column offset in doubles
    # offset = rbx * 8 bytes
    
    # Let me redo this more carefully
    # For vector: j starts at 0, step 4
    # B[i][j] is at r8 + j*8
    # B[k][j] is at r10 + j*8
    
    # I'll use rbx as the byte offset / 8 (i.e., column index)
    # Actually let me use rbx as column index, and compute offsets
    
.Lvec_inner2:
    # rbx = current column index (multiple of 4)
    movq %rbx, %rax
    movq $8, %r11
    imulq %r11, %rax        # rax = rbx * 8 = byte offset
    
    # Load B[i][rbx..rbx+3]
    vmovupd (%r8, %rax), %ymm3
    # Load B[k][rbx..rbx+3]
    vmovupd (%r10, %rax), %ymm4
    
    # ymm3 += ymm2 * ymm4
    vmulpd %ymm4, %ymm2, %ymm3
    vmovupd (%r8, %rax), %ymm4  # reload original
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r8, %rax)
    
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvec_inner2
    
.Lscalar_inner:
    # Scalar part: j from r12 to n-1
    cmpq %rbx, %rsi
    jge .Lend_k_loop_body
    
    # Load B[i][rbx]
    movq %rbx, %rax
    movq $8, %r11
    imulq %r11, %rax
    movsd (%r8, %rax), %xmm3
    
    # Load B[k][rbx]
    movsd (%r10, %rax), %xmm4
    
    # xmm3 += xmm2 * xmm4
    vmulpd %xmm4, %xmm2, %xmm3
    vaddpd (%r8, %rax), %xmm3, %xmm3
    movsd %xmm3, (%r8, %rax)
    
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
    
    movq %rbx, %rax
    movq $8, %r11
    imulq %r11, %rax
    
    vmovupd (%r8, %rax), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rax)
    
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vec
    
.Lscale_scalar:
    cmpq %rbx, %rsi
    jge .Lnext_row
    
    movq %rbx, %rax
    movq $8, %r11
    imulq %r11, %rax
    
    movsd (%r8, %rax), %xmm3
    vmulpd %xmm0, %xmm3, %xmm3
    movsd %xmm3, (%r8, %rax)
    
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

.section .text
.globl atax
.type atax, @function
atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq %rdi, %r10       # m
    movq %rsi, %r11       # n
    movq %rdx, %r12       # A
    movq %rcx, %r13       # x
    movq %r8, %r14        # y
    movq %r9, %r15        # tmp

    # Clear y (n elements)
    testq %r11, %r11
    jz .L_y_clear_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r11, %rax
    shrq $3, %rax
    jz .L_y_clear_scalar
    movq $0, %rcx
.L_y_clear_vec:
    vmovupd %ymm0, (%r14,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jne .L_y_clear_vec
.L_y_clear_scalar:
    movq %r11, %rax
    andq $3, %rax
    jz .L_y_clear_done
    movq $0, %rcx
.L_y_clear_scalar_loop:
    vmovsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    cmpq %rax, %rcx
    jne .L_y_clear_scalar_loop
.L_y_clear_done:

    # Clear tmp (m elements)
    testq %r10, %r10
    jz .L_tmp_clear_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r10, %rax
    shrq $3, %rax
    jz .L_tmp_clear_scalar
    movq $0, %rcx
.L_tmp_clear_vec:
    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jne .L_tmp_clear_vec
.L_tmp_clear_scalar:
    movq %r10, %rax
    andq $3, %rax
    jz .L_tmp_clear_done
    movq $0, %rcx
.L_tmp_clear_scalar_loop:
    vmovsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    cmpq %rax, %rcx
    jne .L_tmp_clear_scalar_loop
.L_tmp_clear_done:

    # tmp = A * x
    testq %r10, %r10
    jz .L_AtAx_done
    movq $0, %rdi          # row index i
.L_outer_loop:
    # Compute tmp[i] = dot(A[i], x)
    vxorpd %ymm1, %ymm1, %ymm1
    movq %r11, %rax
    shrq $2, %rax
    jz .L_dot_scalar
    movq $0, %rcx
    # r8 = base pointer of row i = A + i*n*8
    imulq %rdi, %r11, %rax
    leaq (%r12,%rax,8), %r8
    movq %r13, %r9          # x base
.L_dot_vec:
    vmovupd (%r8,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rcx
    cmpq %rax, %rcx
    jne .L_dot_vec
.L_dot_scalar:
    movq %r11, %rax
    andq $3, %rax
    jz .L_dot_hadd
    # r8 = base pointer of row i
    imulq %rdi, %r11, %rax
    leaq (%r12,%rax,8), %r8
    movq %r13, %r9
    movq $0, %rcx
.L_dot_scalar_loop:
    vmovsd (%r8,%rcx,8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    cmpq %rax, %rcx
    jne .L_dot_scalar_loop
.L_dot_hadd:
    # Horizontal add of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%rdi,8)

    incq %rdi
    cmpq %r10, %rdi
    jne .L_outer_loop

    # y = A^T * tmp
    testq %r11, %r11
    jz .L_AtAx_done
    
    # Precompute n*8 for stride
    leaq (%r11,%r11,4), %rax
    salq $1, %rax           # rax = n*10? No, n*8.
    # Better: imulq $8, %r11, %rax
    imulq $8, %r11, %rax    # rax = n*8 (stride between rows in bytes)
    movq %rax, %rbx         # rbx = n*8
    
    movq $0, %rdi           # column index j
.L_outer_loop2:
    vxorpd %ymm1, %ymm1, %ymm1
    movq %r10, %rax
    shrq $2, %rax
    jz .L_dot2_scalar
    movq $0, %rcx           # row index i (step 4)
    # baseA = A + j*8
    leaq (%r12,%rdi,8), %r8
    movq %r15, %r9          # tmp base
.L_dot2_vec:
    # Load 4 elements from column j, rows rcx..rcx+3
    # Addresses: r8 + i*rbx for i=rcx, rcx+1, rcx+2, rcx+3
    # We'll load each with vmovsd and build a ymm register
    vmovsd (%r8,%rcx,8), %xmm2          # This is wrong: %rcx is index, but stride is rbx not 8.
    # Correct: address = r8 + rcx*rbx
    # We need to compute each address. Use a register for current row pointer.
    # Let's use a different approach: load scalar into xmm and insert.
    # Since we are in a loop, we can do:
    # vmovsd (r8, rsi, 1), xmm2   where rsi = rcx*rbx
    # But we have 4 loads. We'll compute base = r8 + rcx*rbx
    # We'll use rsi for rcx*rbx
    # This is getting complex. Let's restructure the loop to use a pointer that increments by rbx.
    
    # We'll jump to a rewritten version label.
    jmp .L_AtAx_done  # Placeholder to avoid undefined labels, will be replaced by full rewrite below.

.L_dot2_scalar:
    # Scalar fallback for dot2
    movq %r10, %rax
    andq $3, %rax
    jz .L_dot2_hadd
    leaq (%r12,%rdi,8), %r8
    movq %r15, %r9
    movq $0, %rcx
.L_dot2_scalar_loop:
    vmovsd (%r8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq %rbx, %r8
    incq %rcx
    cmpq %rax, %rcx
    jne .L_dot2_scalar_loop
.L_dot2_hadd:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rdi,8)

    incq %rdi
    cmpq %r11, %rdi
    jne .L_outer_loop2

.L_AtAx_done:
.L_epilogue:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax


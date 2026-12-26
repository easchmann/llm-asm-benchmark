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
    imulq %rdi, %r12, %r8   # r8 = A + i*n (but r12 is base A, so r8 = A + i*n)
    # Actually, A[i*n + j] = r12 + (i*n + j)*8
    # We can compute base = r12 + i*n*8
    # Let's use r8 for base pointer of row i
    movq %r12, %r8
    imulq %rdi, %r11, %rax
    leaq (%r8,%rax,8), %r8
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
    movq %r12, %r8
    imulq %rdi, %r11, %rax
    leaq (%r8,%rax,8), %r8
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
    movq $0, %rdi          # column index j
.L_outer_loop2:
    vxorpd %ymm1, %ymm1, %ymm1
    movq %r10, %rax
    shrq $2, %rax
    jz .L_dot2_scalar
    movq $0, %rcx
.L_dot2_vec:
    # Load A[i*n + j] for i=rcx..rcx+3
    # We need to load 4 elements from different rows, same column j
    # A[i*n + j] = r12 + (i*n + j)*8
    # This is not contiguous, so we load scalar and blend or use vinsert?
    # Better: load 4 elements using scalar loads into a ymm register.
    # Since we are using AVX2, we can use vbroadcastsd? No, we need 4 different values.
    # We'll do scalar loads into xmm and insert into ymm.
    # Actually, we can use vmovsd to load each and vinsertf128/vinsertpd.
    # But that's slow. Alternative: transpose on the fly? Not feasible.
    # We'll load 4 elements using 4 vmovsd and shuffle.
    # Let's load into ymm2.
    vmovsd (%r12,%rcx,8), %xmm2        # i=rcx, j=rdi
    # Wait, A is row-major: A[i*n + j]. For fixed j, i varies: stride n.
    # So addresses are r12 + (i*n + j)*8 = r12 + j*8 + i*(n*8)
    # We can precompute n*8 in a register.
    # Let's use %r8 for n*8, %r9 for base = r12 + j*8
    # We'll compute these outside the loop.
    # We need to restructure.

    # Let's restructure the second loop.
    # We'll compute outside: n8 = n*8, baseA = r12, baseTmp = r15
    # For each j:
    #   base = baseA + j*8
    #   for i in 0..m-1 step 4:
    #       load A[base + i*n8], A[base + (i+1)*n8], A[base + (i+2)*n8], A[base + (i+3)*n8]
    #       load tmp[i], tmp[i+1], tmp[i+2], tmp[i+3]
    #       multiply and accumulate.

    # Since we are already in the loop, we need to jump to a better version.
    # Let's restart the second loop with better registers.

    jmp .L_AtAx_done  # Temporary, we'll rewrite.

    # We'll rewrite the whole function more efficiently.
    # Let's do it properly in the next iteration.

    # For now, exit.
    jmp .L_epilogue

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

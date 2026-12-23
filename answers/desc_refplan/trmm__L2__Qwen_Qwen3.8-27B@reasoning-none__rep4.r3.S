    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    # B = alpha * A^T * B
    # A is unit lower triangular: A[i][i]=1, A[k][i] used for k>i
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r15      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A pointer
    movq    %rcx, %r13      # Wait, r13 already has n. Let me use r12 for something else.
    # Let's restart register allocation more carefully.

    # Actually, let me re-plan:
    # r15 = m
    # r14 = A base
    # r13 = B base  
    # r12 = n & ~3 (vector limit)
    # r13 can't be both n and B. Let me use:
    # r15 = m
    # r14 = A base
    # r13 = B base
    # r12 = n (original)
    # rbx = n & ~3 (for vector loop bounds)
    # But rbx is callee saved, so that's fine.

    # Let me redo this properly:
    
trmm_start:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    # Re-push and set up properly
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    movq    %rdi, %r15      # r15 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A base
    movq    %rcx, %r12      # r12 = B base
    movq    %rsi, %rbx
    andq    $-4, %rbx       # rbx = n & ~3 (vector limit)

    # Broadcast alpha to ymm0
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $16, %rsp

    # Outer loop: i = 0 to m-1
    xorl    %r9d, %r9d

.trmm_outer:
    cmpq    %r15, %r9
    jge     .trmm_done

    # r8 = &B[i][0] = B + i*n*8
    movq    %r9, %rax
    imulq   %r13, %rax      # rax = i * n
    salq    $3, %rax        # rax = i * n * 8
    addq    %r12, %rax      # rax = &B[i][0]
    movq    %rax, %r8       # r8 = pointer to row i of B

    # Inner loop: k = i+1 to m-1
    leaq    1(%r9), %r11
    cmpq    %r15, %r11
    jge     .trmm_scale

.trmm_inner:
    # Compute address of A[k][i] = A + (k*m + i) * 8
    movq    %r11, %rax
    imulq   %r15, %rax      # rax = k * m
    addq    %r9, %rax       # rax = k * m + i
    salq    $3, %rax        # rax = (k*m + i) * 8
    addq    %r14, %rax      # rax = &A[k][i]

    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # r10 = &B[k][0] = B + k*n*8
    movq    %r11, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r10

    # Vector loop for j = 0 to (n & ~3) - 1, step 4
    xorl    %ecx, %ecx

.trmm_vec_inner:
    cmpq    %rbx, %rcx
    jge     .trmm_scalar_inner

    # rax = &B[i][j] = r8 + j*8
    leaq    (%r8,%rcx,8), %rax
    
    # rcx2 = &B[k][j] = r10 + j*8
    leaq    (%r10,%rcx,8), %r11  # Can't use r11, it's our k counter. Use different reg.
    
    # Actually, let me use a different approach for the inner vector loop
    # to avoid clobbering k (r11). Let me use r10 for B[k][j] base and 
    # compute offsets directly.

.trmm_vec_inner_fixed:
    # We're back at the start of vector loop. Let me restructure.
    
    # Actually, let me just carefully track registers.
    # In .trmm_vec_inner, we have:
    # r9 = i, r11 = k, r8 = &B[i][0], r10 = &B[k][0], rbx = n&~3
    # ymm2 = broadcast of A[k][i]
    # We need j counter. Use ecx.
    
    # Reset ecx to 0
    xorl    %ecx, %ecx

.trmm_vec_loop:
    cmpq    %rbx, %rcx
    jge     .trmm_scalar_loop

    # &B[i][j] = r8 + rcx*8
    leaq    (%r8,%rcx,8), %rax
    # &B[k][j] = r10 + rcx*8  
    leaq    (%r10,%rcx,8), %rdx

    # B[i][j..j+3] += A[k][i] * B[k][j..j+3]
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rcx), %rcx
    jmp     .trmm_vec_loop

.trmm_scalar_loop:
    # Scalar tail: j from (n & ~3) to n-1
    movq    %rbx, %rcx

.trmm_scalar_inner_loop:
    cmpq    %r13, %rcx
    jge     .trmm_inner_next

    # &B[i][j] = r8 + rcx*8
    leaq    (%r8,%rcx,8), %rax
    # &B[k][j] = r10 + rcx*8
    leaq    (%r10,%rcx,8), %rdx

    # B[i][j] += A[k][i] * B[k][j]
    # A[k][i] is in low 64 bits of ymm2 (and thus xmm2)
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rax), %xmm1, %xmm1
    movsd   %xmm1, (%rax)

    leaq    1(%rcx), %rcx
    jmp     .trmm_scalar_inner_loop

.trmm_inner_next:
    leaq    1(%r11), %r11
    cmpq    %r15, %r11
    jl      .trmm_inner

.trmm_scale:
    # Scale row i by alpha
    xorl    %ecx, %ecx

.trmm_scale_vec:
    cmpq    %rbx, %rcx
    jge     .trmm_scale_scalar

    leaq    (%r8,%rcx,8), %rax
    vmovupd (%rax), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rcx), %rcx
    jmp     .trmm_scale_vec

.trmm_scale_scalar:
    movq    %rbx, %rcx

.trmm_scale_scalar_loop:
    cmpq    %r13, %rcx
    jge     .trmm_outer_next

    leaq    (%r8,%rcx,8), %rax
    vmulsd  (%rax), %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    leaq    1(%rcx), %rcx
    jmp     .trmm_scale_scalar_loop

.trmm_outer_next:
    leaq    1(%r9), %r9
    jmp     .trmm_outer

.trmm_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits

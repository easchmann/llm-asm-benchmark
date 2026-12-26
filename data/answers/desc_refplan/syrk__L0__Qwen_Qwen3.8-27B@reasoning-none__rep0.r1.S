    .text
    .globl syrk
    .type  syrk, @function

syrk:
    # System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # m
    movq    %rdx, %r14      # C base
    movq    %rcx, %r15      # A base

    # Save alpha and beta
    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    xorl    %r8d, %r8d      # i = 0

.Louter_loop:
    # r8 = i
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14, %rax, 8), %r9   # r9 = &C[i][0]

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r15, %rax, 8), %r10  # r10 = &A[i][0]

    xorl    %r11d, %r11d    # j = 0

.Linner_loop:
    # r11 = j
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %r11  # r11 = &A[j][0]

    # Dot product: sum A[i][k]*A[j][k] for k=0..m-1
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm5, %xmm5, %xmm5

    movq    %r10, %r12t     # r12t = A row i ptr (use r12? no, r12 is n)
    # Let's use r10 and r11 as pointers, but we need to keep r11 as index?
    # Let's restructure registers:
    # r8 = i, r9 = C row i ptr
    # r10 = A row i ptr
    # r11 = j index
    # r12 = A row j ptr
    # r13 = m (saved)
    # r14 = C base (not needed inside loops if r9 advances)
    # r15 = A base

    # Actually, let's use:
    # r8 = i
    # r9 = C[i] pointer
    # r10 = A[i] pointer
    # r11 = j
    # r12 = A[j] pointer
    # rbx = m & ~3
    # r13 = m

    movq    %r10, %r13t     # temp for A[i] pointer? No, let's use rax/rbx for loop counter
    
    # Let's stick to:
    # r10 = ptr to A[i]
    # r12 = ptr to A[j]
    
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r12  # r12 = &A[j][0]

    # Vector dot product
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm5, %xmm5, %xmm5

    movq    %r10, %r14      # r14 = ptr A[i]
    movq    %r12, %r15      # r15 = ptr A[j]
    movq    %rbx, %rax      # rax = vec count in doubles = m & ~3

.Ldot_vec:
    cmpq    $4, %rax
    jl      .Ldot_vec_done
    vmovupd (%r14), %ymm0
    vmovupd (%r15), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %rax
    jmp     .Ldot_vec

.Ldot_vec_done:
    # Scalar tail
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = scalar count

.Ldot_scalar:
    testq   %rax, %rax
    je      .Ldot_reduce
    vmovsd  (%r14), %xmm0
    vmovsd  (%r15), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    addq    $8, %r14
    addq    $8, %r15
    subq    $1, %rax
    jmp     .Ldot_scalar

.Ldot_reduce:
    # Sum ymm2 (4 doubles) into scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    # Now xmm2 has 2 doubles [sum0+sum2, sum1+sum3]
    vmovlhps %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    # Add scalar part
    vaddsd  %xmm5, %xmm2, %xmm2
    # xmm2 = dot product

    # C[i][j] = beta*C[i][j] + alpha*dot
    # r9 points to C[i][0], need C[i][j] = r9 + 8*j
    movq    %r8, %rax
    # Wait, r8 is i. We need j which is in r11.
    # r11 was modified? No, r11 is still j.
    # But we used r11 to compute r12. So r11 is still j.
    
    leaq    (%r9, %r11, 8), %rax

    vmovsd  (%rax), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0    # beta * C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2    # alpha * dot
    vaddsd  %xmm2, %xmm0, %xmm0    # sum
    vmovsd  %xmm0, (%rax)

    addq    $1, %r11
    cmpq    %r8, %r11
    jle     .Linner_loop

    # Next i
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

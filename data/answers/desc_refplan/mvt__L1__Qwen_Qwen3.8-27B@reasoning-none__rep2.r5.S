    .text
    .globl mvt
    .type mvt, @function
    .p2align 4

mvt:
    # Save callee-saved registers we use (though we only use caller-saved + rbx, r12-r15)
    # Actually, let's just use the available registers carefully.
    # System V: rdi=n, rsi=x1, rdx=x2, rcx=y1, r8=y2, r9=A
    # We need to save rbx (y2), r12-r15 (other pointers), r10, r11
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # x1
    movq    %rdx, %r14    # x2
    movq    %rcx, %r15    # y_1
    movq    %r8,  %rbx    # y_2
    movq    %r9,  %r10    # A
    xorl    %r11d, %r11d  # i = 0

.Lrow_loop:
    # Compute base offset for row i: A + i*n*8
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r10, %rax    # rax = pointer to A[i][0]

    # Zero accumulator for dot product
    vpxor   %ymm0, %ymm0, %ymm0

    # vec_len = n & ~3
    movq    %r12, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .Lscalar_start

    xorl    %esi, %esi    # j = 0

.Lvec_loop:
    # rcx = j*8
    movq    %rsi, %rcx
    shlq    $3, %rcx

    # Load A[i][j..j+3]
    vmovupd (%rax, %rcx, 1), %ymm1
    # Load y_1[j..j+3]
    vmovupd (%r15, %rcx, 1), %ymm2
    # ymm3 = A * y_1
    vmulpd  %ymm2, %ymm1, %ymm3
    # ymm0 += A * y_1
    vaddpd  %ymm3, %ymm0, %ymm0

    # Load y_2[j..j+3]
    vmovupd (%rbx, %rcx, 1), %ymm4
    # Load x2[j..j+3]
    vmovupd (%r14, %rcx, 1), %ymm5
    # ymm3 = A * y_2
    vmulpd  %ymm4, %ymm1, %ymm3
    # ymm5 += A * y_2
    vaddpd  %ymm3, %ymm5, %ymm5
    # Store back to x2
    vmovupd %ymm5, (%r14, %rcx, 1)

    addl    $4, %esi
    cmpq    %rdi, %rsi
    jb      .Lvec_loop

.Lscalar_start:
    # Reduce ymm0 to scalar in xmm0
    # Add upper 128 bits to lower
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # Now xmm0 has 2 doubles; swap and add
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0

    # Save dot product in xmm4
    vmovsd  %xmm0, %xmm4

    # Check if we need scalar tail
    movq    %rdi, %rax        # rax = vec_len
    cmpq    %r12, %rax
    je      .Lupdate_x1

.Lscalar_loop:
    # rax = j (starting from vec_len)
    # Compute A[i][j] offset
    movq    %r11, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx

    # Compute j*8 offset
    movq    %rax, %rcx
    shlq    $3, %rcx

    # Load A[i][j]
    vmovsd  (%r10, %rdx, 1), %xmm0

    # Load y_1[j]
    vmovsd  (%r15, %rcx, 1), %xmm1

    # xmm2 = A[i][j] * y_1[j]
    vmulsd  %xmm1, %xmm0, %xmm2

    # dot += A[i][j] * y_1[j]
    vaddsd  %xmm2, %xmm4, %xmm4

    # Load y_2[j]
    vmovsd  (%rbx, %rcx, 1), %xmm3

    # Load x2[j]
    vmovsd  (%r14, %rcx, 1), %xmm5

    # xmm2 = A[i][j] * y_2[j]
    vmulsd  %xmm3, %xmm0, %xmm2

    # x2[j] += A[i][j] * y_2[j]
    vaddsd  %xmm2, %xmm5, %xmm5

    # Store back
    vmovsd  %xmm5, (%r14, %rcx, 1)

    incq    %rax
    cmpq    %r12, %rax
    jb      .Lscalar_loop

.Lupdate_x1:
    # x1[i] += dot
    movq    %r11, %rax
    shlq    $3, %rax
    vmovsd  (%r13, %rax, 1), %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rax, 1)

.Lnext_row:
    incq    %r11
    cmpq    %r12, %r11
    jb      .Lrow_loop

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits

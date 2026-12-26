    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

    # r12 = n & -4  (vector count, multiple of 4)
    movq    %rsi, %r12
    andq    $-4, %r12

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl    %r9d, %r9d         # i = 0

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = &B[i][0] = B + 8*n*i
    movq    %rsi, %rax
    imulq   %r9, %rax
    leaq    (%rcx, %rax, 8), %r8

    # k = i+1
    leaq    1(%r9), %r11

    # If k >= m, skip inner loop
    cmpq    %rdi, %r11
    jge     .Lscale_row

.Lk_loop:
    # Load A[k*m + i]
    movq    %rdi, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    vmovsd  (%rdx, %rax, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r10 = &B[k][0] = B + 8*n*k
    movq    %rsi, %rax
    imulq   %r11, %rax
    leaq    (%rcx, %rax, 8), %r10

    # Vector part: j = 0 to r12-1, step 4
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscalar_tail

.Lvector_loop:
    vmovupd (%r8, %rbx, 8), %ymm3    # B[i][j..j+3]
    vmovupd (%r10, %rbx, 8), %ymm4   # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvector_loop

.Lscalar_tail:
    # Scalar part: j = r12 to n-1
    cmpq    %rsi, %rbx
    jge     .Lnext_k
.Lscalar_loop:
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmovsd  (%r10, %rbx, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_loop

.Lnext_k:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    # Scale row i by alpha
    # Vector part
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscale_tail
.Lscale_vec:
    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lscale_vec

.Lscale_tail:
    cmpq    %rsi, %rbx
    jge     .Lrow_done
.Lscale_scalar:
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscale_scalar

.Lrow_done:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    # Save original n (r12 = n & ~3, vector count)
    movq    %rsi, %r12
    andq    $-4, %r12

    # Broadcast alpha to all 4 doubles of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over rows i (r9 = i)
    xorq    %r9, %r9
.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = B + 8*n*i
    movq    %rcx, %r8
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r8

    # k = i+1 (r11 = k)
    leaq    1(%r9), %r11

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # Broadcast A[k][i] into ymm2
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part: for j = 0; j < vec_count; j += 4
    xorq    %rbx, %rbx
.Lvec_inner:
    cmpq    %r12, %rbx
    jge     .Lscalar_tail

    # ymm3 = B[i][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm3

    # r10 = B + 8*(k*n + j)
    movq    %r11, %r10
    imulq   %rsi, %r10          # k*n
    leaq    (%rcx,%r10,8), %r10
    leaq    (%r10,%rbx,8), %r10 # B + 8*(k*n + j)

    # ymm4 = B[k][j..j+3]
    vmovupd (%r10), %ymm4

    # B[i][j] += A[k][i] * B[k][j]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    # Store back
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvec_inner

.Lscalar_tail:
    # Scalar part: for j = vec_count; j < n; j++
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    # vmovsd  B[i][j]
    vmovsd  (%r8,%rbx,8), %xmm3
    # r10 = B + 8*(k*n + j)
    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10
    leaq    (%r10,%rbx,8), %r10
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscalar_tail

.Lnext_k:
    incq    %r11
    jmp     .Lk_loop

.Lscale_row:
    # Scale row i by alpha
    xorq    %rbx, %rbx
.Lscale_vec:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_i
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lscale_scalar

.Lnext_i:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

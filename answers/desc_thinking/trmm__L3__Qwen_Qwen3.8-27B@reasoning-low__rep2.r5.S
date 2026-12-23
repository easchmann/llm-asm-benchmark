    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B
    # %xmm0 = alpha

    # for i = 0 to m-1:
    xorq    %r11, %r11
.Louter:
    cmpq    %r12, %r11
    jge     .Lend

    # i = %r11
    # &B[i][0] = B + i*n*8
    movq    %r13, %r10
    imulq   %r11, %r10
    shlq    $3, %r10
    leaq    (%r15, %r10), %rbx        # %rbx = &B[i][0]

    # for k = i+1 to m-1:
    leaq    1(%r11), %rax
.Lkloop:
    cmpq    %r12, %rax
    jge     .Lscale_row

    # k = %rax
    # A[k][i] is at A + (k*m + i) * 8
    movq    %r12, %r10
    imulq   %rax, %r10
    addq    %r11, %r10

    # Load and broadcast A[k][i]
    movsd   (%r14, %r10, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2          # %ymm2 = [a, a, a, a]

    # &B[k][0] = B + k*n*8
    movq    %r13, %r10
    imulq   %rax, %r10
    shlq    $3, %r10
    leaq    (%r15, %r10), %r8         # %r8 = &B[k][0]

    # YMM part: n/4 iterations
    movq    %r13, %r10
    shrq    $2, %r10                   # n/4
    leaq    (%rbx), %r9               # %r9 = &B[i][0] (running ptr)

.Lymm:
    testq   %r10, %r10
    jz      .Ltail
    vmovupd (%r8), %ymm3              # B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3       # a * B[k][j..j+3]
    vmovupd (%r9), %ymm4              # B[i][j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4       # B[i][j..j+3] += a*B[k][j..j+3]
    vmovupd %ymm4, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jmp     .Lymm

.Ltail:
    # Scalar tail: n%4 iterations
    movq    %r13, %r10
    andq    $3, %r10                   # n%4
.Lscalar:
    testq   %r10, %r10
    jz      .Lnext_k
    movsd   (%r8), %xmm3              # B[k][j]
    mulsd   %xmm2, %xmm3              # a * B[k][j]
    addsd   %xmm3, (%r9)              # B[i][j] += a*B[k][j]
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jmp     .Lscalar

.Lnext_k:
    incq    %rax
    jmp     .Lkloop

.Lscale_row:
    # Scale B[i] by alpha
    # %rbx = &B[i][0] (still valid)
    movq    %r13, %r10
    shrq    $2, %r10                   # n/4
    leaq    (%rbx), %r8               # %r8 = &B[i][0] (running ptr)

    # Broadcast alpha
    vbroadcastsd %xmm0, %ymm1          # %ymm1 = [alpha, alpha, alpha, alpha]

.Lscale_ymm:
    testq   %r10, %r10
    jz      .Lscale_tail
    vmovupd (%r8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %r8
    decq    %r10
    jmp     .Lscale_ymm

.Lscale_tail:
    movq    %r13, %r10
    andq    $3, %r10                   # n%4
.Lscale_scalar:
    testq   %r10, %r10
    jz      .Lnext_i
    mulsd   %xmm0, (%r8)
    addq    $8, %r8
    decq    %r10
    jmp     .Lscale_scalar

.Lnext_i:
    incq    %r11
    jmp     .Louter

.Lend:
    vzeroupper
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm

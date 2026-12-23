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
    pushq   %r9
    pushq   %r8

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B
    # %xmm0 = alpha

    # --- Triangular multiply: B[i][j] += A[k][i]*B[k][j] for k>i ---
    movq    $0, %rax
.Louter:
    cmpq    %r12, %rax
    jge     .Lscale

    # %rbx = &B[i][0] = B + i*n*8
    movq    %r13, %rbx
    imulq   %rax, %rbx
    shlq    $3, %rbx
    leaq    (%r15, %rbx), %rbx

    leaq    1(%rax), %rcx     # k = i+1
.Lmid:
    cmpq    %r12, %rcx
    jge     .Lnext_i

    # %xmm1 = A[k*m + i]
    movq    %r12, %r11
    imulq   %rcx, %r11
    addq    %rax, %r11
    movsd   (%r14, %r11, 8), %xmm1

    # %r10 = &B[k][0] = B + k*n*8
    movq    %r13, %r10
    imulq   %rcx, %r10
    shlq    $3, %r10
    leaq    (%r15, %r10), %r10

    movq    %rbx, %r8         # ptr into row i
    movq    %r10, %r9         # ptr into row k

    # split n into YMM groups and scalar tail
    movq    %r13, %r11
    movq    %r13, %r10
    shrq    $3, %r11          # n/8 full YMM iterations
    andq    $7, %r10          # n%8 scalar tail

.Lymm:
    testq   %r11, %r11
    jz      .Ltail
    vfmaddpd %xmm1, (%r9), (%r8), (%r8)
    addq    $64, %r8
    addq    $64, %r9
    decq    %r11
    jmp     .Lymm

.Ltail:
    testq   %r10, %r10
    jz      .Lnext_k
    movsd   (%r9), %xmm2
    vfmulsd %xmm1, %xmm2, (%r8), (%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jmp     .Ltail

.Lnext_k:
    incq    %rcx
    jmp     .Lmid

.Lnext_i:
    incq    %rax
    jmp     .Louter

    # --- Scale: B[i][j] *= alpha for all i,j ---
.Lscale:
    movq    $0, %rax
.Lscale_row:
    cmpq    %r12, %rax
    jge     .Lend

    movq    %r13, %rbx
    imulq   %rax, %rbx
    shlq    $3, %rbx
    leaq    (%r15, %rbx), %rbx

    movq    %rbx, %r8
    movq    %r13, %r11
    movq    %r13, %r10
    shrq    $3, %r11
    andq    $7, %r10

.Lscale_ymm:
    testq   %r11, %r11
    jz      .Lscale_tail
    vmovupd (%r8), %ymm1
    vmulpd  %xmm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $64, %r8
    decq    %r11
    jmp     .Lscale_ymm

.Lscale_tail:
    testq   %r10, %r10
    jz      .Lnext_scale_row
    vmulsd  %xmm0, (%r8), (%r8)
    addq    $8, %r8
    decq    %r10
    jmp     .Lscale_tail

.Lnext_scale_row:
    incq    %rax
    jmp     .Lscale_row

.Lend:
    vzeroupper
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm

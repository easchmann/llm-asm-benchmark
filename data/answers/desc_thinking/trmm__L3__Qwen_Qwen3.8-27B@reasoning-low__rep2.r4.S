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

    # --- Phase 1: Triangular multiply ---
    # For each i, for each k > i, for each j: B[i][j] += A[k][i] * B[k][j]
    movq    $0, %rax
.Louter:
    cmpq    %r12, %rax
    jge     .Lscale

    # %rbx = &B[i][0]
    movq    %r13, %rbx
    imulq   %rax, %rbx
    shlq    $3, %rbx
    leaq    (%r15, %rbx), %rbx

    leaq    1(%rax), %rcx     # k = i+1
.Lmid:
    cmpq    %r12, %rcx
    jge     .Lnext_i

    # %xmm1 = A[k*m + i]
    movq    %r12, %r10
    imulq   %rcx, %r10
    addq    %rax, %r10
    movsd   (%r14, %r10, 8), %xmm1

    # Broadcast %xmm1 to all 4 lanes of %ymm1
    vshufpd   $0, %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    # %r9 = &B[k][0]
    movq    %r13, %r10
    imulq   %rcx, %r10
    shlq    $3, %r10
    leaq    (%r15, %r10), %r9

    movq    %rbx, %r8         # ptr into B[i] row

    # n/4 YMM iterations, n%4 scalar tail
    movq    %r13, %r10
    shrq    $2, %r10
    movq    %r13, %r11
    andq    $3, %r11

.Lymm:
    testq   %r10, %r10
    jz      .Ltail
    vmovupd (%r8), %ymm3
    vmovupd (%r9), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jmp     .Lymm

.Ltail:
    testq   %r11, %r11
    jz      .Lnext_k
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jmp     .Ltail

.Lnext_k:
    incq    %rcx
    jmp     .Lmid

.Lnext_i:
    incq    %rax
    jmp     .Louter

    # --- Phase 2: Scale B by alpha ---
.Lscale:
    # Broadcast alpha to all 4 lanes of %ymm2
    vshufpd   $0, %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm2, %ymm2

    movq    $0, %rax
.Lscale_row:
    cmpq    %r12, %rax
    jge     .Lend

    # %rbx = &B[i][0]
    movq    %r13, %rbx
    imulq   %rax, %rbx
    shlq    $3, %rbx
    leaq    (%r15, %rbx), %rbx

    movq    %rbx, %r8
    movq    %r13, %r10
    shrq    $2, %r10
    movq    %r13, %r11
    andq    $3, %r11

.Lscale_ymm:
    testq   %r10, %r10
    jz      .Lscale_tail
    vmovupd (%r8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %r8
    decq    %r10
    jmp     .Lscale_ymm

.Lscale_tail:
    testq   %r11, %r11
    jz      .Lnext_scale_row
    movsd   (%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)
    addq    $8, %r8
    decq    %r11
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

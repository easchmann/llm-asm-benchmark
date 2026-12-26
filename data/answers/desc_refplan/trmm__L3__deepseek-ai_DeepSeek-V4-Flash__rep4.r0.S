    .text
    .globl trmm

trmm:
    pushq   %rbx
    pushq   %r12

    # alpha broadcast to ymm15
    vbroadcastsd %xmm0, %ymm15

    # r12 = n & -4 (vector count)
    movq    %rsi, %r12
    andq    $-4, %r12

    # rbx = j (used as scalar loop index)
    # r9 = i (row index)
    xorl    %r9d, %r9d

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # pointer to row i of B: r8 = B + n*i*8
    movq    %rcx, %r8
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx, %rax, 8), %r8

    # k = i+1
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lno_k

.Lk_loop:
    # load A[k][i] into ymm2 broadcast: address = A + 8*(k*m+i)
    movq    %rdx, %rax
    movq    %r11, %r10
    imulq   %rdi, %r10
    addq    %r9, %r10
    vmovsd  (%rdx, %r10, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # vector loop j = 0 to n-4 step 4
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscalar_tail_k

.Lvec_k:
    vmovupd (%r8, %rbx, 8), %ymm3
    # row k of B: r10 = B + n*k*8 + j*8
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%rcx, %rax, 8), %r10
    vmovupd (%r10, %rbx, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvec_k

.Lscalar_tail_k:
    # scalar tail for this k (j from r12 to n-1)
    cmpq    %rsi, %rbx
    jge     .Lnext_k

.Lscalar_k:
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%rcx, %rax, 8), %r10
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmovsd  (%r10, %rbx, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_k

.Lnext_k:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lno_k:
    # scale row i by alpha
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscalar_scale

.Lvec_scale:
    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvec_scale

.Lscalar_scale:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
.Lscalar_s_loop:
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_s_loop

.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    subq    $16, %rsp

    # rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    movq    %rsi, %r12          # r12 = n
    andq    $-4, %r12           # r12 = n & ~3

    vzeroupper
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast
    movsd   %xmm0, 0(%rsp)      # save alpha on stack

    movq    $0, %r9             # i = 0

.Lrow_loop:
    # &B row i = rcx + i*rsi*8
    movq    %r9, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    addq    %rcx, %rax
    movq    %rax, %r8           # r8 = &B[i][0]

    movq    %r9, %r11
    incq    %r11                # k = i+1

    cmpq    %rdi, %r11
    jge     .Lscale_row

.Lk_loop:
    # &A[k][i] = rdx + (k*rdi + r9)*8
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %rdx, %rax
    movq    %rax, %r13          # r13 = &A[k][i]

    # &B row k = rcx + k*rsi*8
    movq    %r11, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    addq    %rcx, %rax          # rax = &B[k][0]

    vbroadcastsd (%r13), %ymm2  # ymm2 = A[k][i] broadcast

    movq    $0, %rbx            # j = 0

.Lvec_j:
    cmpq    %r12, %rbx
    jge     .Lscalar_j

    vmovupd (%rax, %rbx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r8, %rbx, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rbx, 8)

    addq    $4, %rbx
    jmp     .Lvec_j

.Lscalar_j:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    movsd   (%r13), %xmm1       # xmm1 = A[k][i]

.Lscalar_inner:
    movsd   (%rax, %rbx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r8, %rbx, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r8, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_inner

.Lnext_k:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    movq    $0, %rbx

.Lvec_scale:
    cmpq    %r12, %rbx
    jge     .Lscalar_scale

    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)

    addq    $4, %rbx
    jmp     .Lvec_scale

.Lscalar_scale:
    cmpq    %rsi, %rbx
    jge     .Lnext_row

    movsd   0(%rsp), %xmm1
    movsd   (%r8, %rbx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_scale

.Lnext_row:
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow_loop

    addq    $16, %rsp
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

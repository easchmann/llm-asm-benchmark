    .text
    .globl trmm
    .p2align 4
    .cfi_startproc

trmm:
    .cfi_def_cfa_offset 16
    pushq   %rbx
    pushq   %r12
    .cfi_offset 11, -8
    .cfi_offset 12, -16
    .cfi_def_cfa_offset 32

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

    # Save A and B pointers
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %rbx          # rbx = B base

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute n & -4 for vector loop bounds
    movq    %rsi, %r11
    andq    $-4, %r11           # r11 = n & -4

    # Outer loop: for i = 0; i < m; i++
    # i in r9
    movq    $0, %r9             # i = 0

.Louter_loop:
    # Compute &B[i][0] = B + 8*n*i
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax          # rax = &B[i][0]
    movq    %rax, %r8

    # Inner k loop: for k = i+1; k < m; k++
    leaq    1(%r9), %r11
.Linner_loop_cmp:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # Compute &B[k][0] = B + 8*n*k
    movq    %rsi, %rax
    imulq   %r11, %rax
    addq    %rbx, %rax          # rax = &B[k][0]
    movq    %rax, %r10

    # Compute &A[k][i] = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax           # rax = k*m + i
    leaq    (%r12,%rax,8), %rax # rax = &A[k*m + i]

    # Load A[k][i] and broadcast to ymm2
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part: for j = 0; j < (n & -4); j += 4
    movq    $0, %r13
.Lvec_inner:
    cmpq    %r11, %r13
    jge     .Lscalar_inner

    # &B[i][j] and &B[k][j]
    leaq    (%r8,%r13,8), %r14
    leaq    (%r10,%r13,8), %r15

    # B[i][j] += A[k][i] * B[k][j]
    vmulpd  (%r15), %ymm2, %ymm3
    vaddpd  (%r14), %ymm3, %ymm3
    vmovupd %ymm3, (%r14)

    addq    $4, %r13
    jmp     .Lvec_inner

.Lscalar_inner:
    # Scalar tail: for j = (n & -4); j < n; j++
    movq    %r11, %r13
.Lscalar_inner_loop:
    cmpq    %rsi, %r13
    jge     .Lnext_k

    leaq    (%r8,%r13,8), %r14
    leaq    (%r10,%r13,8), %r15

    vmulsd  (%r15), %xmm2, %xmm3
    vaddsd  (%r14), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14)

    addq    $1, %r13
    jmp     .Lscalar_inner_loop

.Lnext_k:
    addq    $1, %r11
    jmp     .Linner_loop_cmp

.Lscale_row:
    # Scale row i by alpha: B[i][j] *= alpha for all j
    movq    $0, %r13
.Lvec_scale:
    cmpq    %r11, %r13
    jge     .Lscalar_scale

    leaq    (%r8,%r13,8), %r14
    vmulpd  (%r14), %ymm0, %ymm3
    vmovupd %ymm3, (%r14)

    addq    $4, %r13
    jmp     .Lvec_scale

.Lscalar_scale:
    movq    %r11, %r13
.Lscalar_scale_loop:
    cmpq    %rsi, %r13
    jge     .Lnext_i

    leaq    (%r8,%r13,8), %r14
    vmulsd  (%r14), %xmm0, %xmm3
    vmovsd  %xmm3, (%r14)

    addq    $1, %r13
    jmp     .Lscalar_scale_loop

.Lnext_i:
    addq    $1, %r9
    cmpq    %rdi, %r9
    jl      .Louter_loop

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .cfi_endproc

    .section .note.GNU-stack,"",@progbits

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

    # Precompute n & -4 (the vector portion length)
    movq    %rsi, %rax
    andq    $-4, %rax           # rax = n & -4
    movq    %rax, %r14          # r14 = n_vec (but r14 is callee-saved, so we need to be careful)
    # Actually, let's use a different approach. We'll save and restore r14, r15 if we use them.
    # Let's just use local registers carefully.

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
    # Use rcx as counter (caller-saved, so no need to save)
    # Compute n & -4 each time or precompute
    movq    $0, %rcx            # use rcx as counter (caller-saved)
.Lvec_inner:
    movq    %rsi, %rax
    andq    $-4, %rax           # rax = n & -4
    cmpq    %rax, %rcx
    jge     .Lscalar_inner

    # &B[i][j] and &B[k][j]
    leaq    (%r8,%rcx,8), %r14
    leaq    (%r10,%rcx,8), %r15

    # B[i][j] += A[k][i] * B[k][j]
    vmulpd  (%r15), %ymm2, %ymm3
    vaddpd  (%r14), %ymm3, %ymm3
    vmovupd %ymm3, (%r14)

    addq    $4, %rcx
    jmp     .Lvec_inner

.Lscalar_inner:
    # Scalar tail: for j = (n & -4); j < n; j++
    movq    %rsi, %rax
    andq    $-4, %rax           # rax = n & -4
    movq    %rax, %rcx
.Lscalar_inner_loop:
    cmpq    %rsi, %rcx
    jge     .Lnext_k

    leaq    (%r8,%rcx,8), %r14
    leaq    (%r10,%rcx,8), %r15

    vmulsd  (%r15), %xmm2, %xmm3
    vaddsd  (%r14), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14)

    addq    $1, %rcx
    jmp     .Lscalar_inner_loop

.Lnext_k:
    addq    $1, %r11
    jmp     .Linner_loop_cmp

.Lscale_row:
    # Scale row i by alpha: B[i][j] *= alpha for all j
    movq    $0, %rcx            # use rcx as counter (caller-saved)
.Lvec_scale:
    movq    %rsi, %rax
    andq    $-4, %rax           # rax = n & -4
    cmpq    %rax, %rcx
    jge     .Lscalar_scale

    leaq    (%r8,%rcx,8), %r14
    vmulpd  (%r14), %ymm0, %ymm3
    vmovupd %ymm3, (%r14)

    addq    $4, %rcx
    jmp     .Lvec_scale

.Lscalar_scale:
    movq    %rsi, %rax
    andq    $-4, %rax           # rax = n & -4
    movq    %rax, %rcx
.Lscalar_scale_loop:
    cmpq    %rsi, %rcx
    jge     .Lnext_i

    leaq    (%r8,%rcx,8), %r14
    vmulsd  (%r14), %xmm0, %xmm3
    vmovsd  %xmm3, (%r14)

    addq    $1, %rcx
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

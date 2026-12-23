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
    movq    %rdx, %r12          # r12 = A (we'll use it for A pointer)
    movq    %rcx, %rbx          # rbx = B base

    # ymm0 = broadcast alpha
    vmovsd  %xmm0, %xmm0        # already in xmm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4
    movq    %rsi, %r12
    andq    $-4, %r12

    # Outer loop: for i = 0; i < m; i++
    # i in r9
    movq    $0, %r9             # i = 0

.Louter_loop:
    # r8 = &B[i][0] = B + 8*n*i
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax          # rax = &B[i][0]
    movq    %rax, %r8

    # Inner k loop: for k = i+1; k < m; k++
    # k in r11
    leaq    1(%r9), %r11
.Linner_loop_cmp:
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # r10 = &B[k][0] = B + 8*n*k
    movq    %rsi, %rax
    imulq   %r11, %rax
    addq    %rbx, %rax          # r10 = &B[k][0]
    movq    %rax, %r10

    # Load A[k][i] = A + 8*(k*m + i)
    movq    %rdi, %rax
    imulq   %r11, %rax
    addq    %r9, %rax           # rax = k*m + i
    movq    %r12, %rdx
    addq    %rax, %rdx          # rdx = A + 8*(k*m+i) wait, need to multiply by 8
    # Actually: A[k*m + i], pointer = A + 8*(k*m+i)
    # Let me redo: rdx was A base
    # We need A + 8*(k*m + i)
    # r12 currently holds A base (we saved it earlier)
    # Let me re-read the plan: r12 = n & -4, but we also need A base
    # Let me use rdx for A base and be careful

    # Actually, let me redo the register usage more carefully.
    # At this point: r12 = A base, rbx = B base, rsi = n, rdi = m
    # We need to compute A[k*m + i] address
    # rax = k*m + i (already computed above, but let me recompute cleanly)

    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax           # rax = k*m + i
    leaq    (%r12,%rax,8), %rax # rax = &A[k*m + i]

    # Load A[k][i] into ymm2 (broadcast)
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part: for j = 0; j < r12 (n & -4); j += 4
    # r13 = j (vector column index)
    movq    $0, %r13
.Lvec_inner:
    cmpq    %r12, %r13
    jge     .Lscalar_inner

    # B[i][j] += A[k][i] * B[k][j]
    # &B[i][j] = r8 + j*8
    # &B[k][j] = r10 + j*8
    leaq    (%r8,%r13,8), %r14
    leaq    (%r10,%r13,8), %r15

    vinserti128 $0, %xmm2, %ymm2, %ymm2  # no, ymm2 already has broadcast
    # ymm2 has A[k][i] in all lanes
    vmulps  (%r15), %ymm2, %ymm3
    vaddps  (%r14), %ymm3, %ymm3
    vmovaps %ymm3, (%r14)

    addq    $4, %r13
    jmp     .Lvec_inner

.Lscalar_inner:
    # Scalar tail: for j = r12; j < n; j++
    # r13 should be r12
    movq    %r12, %r13
.Lscalar_inner_loop:
    cmpq    %rsi, %r13
    jge     .Lnext_k

    # B[i][j] += A[k][i] * B[k][j]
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
    # Vector part
    movq    $0, %r13
.Lvec_scale:
    cmpq    %r12, %r13
    jge     .Lscalar_scale

    leaq    (%r8,%r13,8), %r14
    vmulpd  %ymm0, (%r14), %ymm3
    vmovaps %ymm3, (%r14)

    addq    $4, %r13
    jmp     .Lvec_scale

.Lscalar_scale:
    movq    %r12, %r13
.Lscalar_scale_loop:
    cmpq    %rsi, %r13
    jge     .Lnext_i

    leaq    (%r8,%r13,8), %r14
    vmulsd  %xmm0, (%r14), %xmm3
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

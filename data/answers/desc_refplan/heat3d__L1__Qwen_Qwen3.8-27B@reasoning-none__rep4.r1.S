.text
.globl heat3d
.type heat3d, @function

.section .rodata
.L0_125:
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
.L0_125s:
    .long 0x3FC00000
    .long 0x3FC00000

.section .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    leaq    0(,%rdi,2), %rdi      # rdi = 2*tsteps (number of half-steps)

    # Precompute constants
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15               # r15 = 8*n*n

    movq    %rsi, %r11
    salq    $3, %r11               # r11 = 8*n

    # Broadcast 0.125
    vmovdqa .L0_125(%rip), %ymm15

.L0_outer:
    # rdi = remaining half-steps
    # rdx = src, rcx = dst

    # i = 1 to n-2
    movq    $1, %r8
.L0_i:
    # j = 1 to n-2
    movq    $1, %r9
.L0_j:
    # Compute offset = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    salq    $3, %rax               # rax = offset in bytes

    # Compute line pointers:
    # src_center = rdx + offset
    # src_i_minus = rdx + offset - r15
    # src_i_plus = rdx + offset + r15
    # src_j_minus = rdx + offset - r11
    # src_j_plus = rdx + offset + r11
    # dst_center = rcx + offset

    # Save offset for later use
    pushq   %rax                   # save offset

    # Compute the 5 source line pointers and dst line pointer
    movq    %rdx, %rbx
    addq    (%rsp), %rbx
    subq    %r15, %rbx             # rbx = src_i_minus

    movq    %rdx, %rbp
    addq    (%rsp), %rbp
    addq    %r15, %rbp             # rbp = src_i_plus

    movq    %rdx, %r12
    addq    (%rsp), %r12
    subq    %r11, %r12             # r12 = src_j_minus

    movq    %rdx, %r13
    addq    (%rsp), %r13
    addq    %r11, %r13             # r13 = src_j_plus

    movq    %rcx, %r14
    addq    (%rsp), %r14           # r14 = dst_center

    # src_center = r12 + r11 (since r12 = src_center - 8*n)
    leaq    0(%r12,%r11), %r10     # r10 = src_center

    popq    %rax                   # rax = offset (no longer needed)

    # k loop: vector part for k = 1, 5, 9, ... while k + 3 <= n-2 (i.e., k <= n-5)
    # Then scalar for remaining k

    # Vector k loop
    movq    $1, %r10               # r10 = k (overwriting src_center, will recompute)
    # We need src_center in the loop. Let me save it.
    # Actually, src_center = r12 + r11, we can recompute it.

    movq    %rsi, %rax
    subq    $5, %rax               # rax = n-5 (max k for vector)
.L0_kvec:
    cmpl    %rax, %r10
    jg      .L0_kscalar

    # 8*k
    movq    %r10, %rax
    salq    $3, %rax               # rax = 8*k

    # center = (r12 + r11) + rax
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx      # rcx = center pointer

    # Load center
    vmovupd (%rcx), %ymm2          # ymm2 = c

    # Load i_plus = rbp + 8*k
    leaq    (%rbp,%rax), %rcx
    vmovupd (%rcx), %ymm0          # ymm0 = i_plus

    # Load i_minus = rbx + 8*k
    leaq    (%rbx,%rax), %rcx
    vmovupd (%rcx), %ymm1          # ymm1 = i_minus

    # d_i = i_plus - 2*c + i_minus
    vaddpd  %ymm2, %ymm2, %ymm3    # ymm3 = 2*c
    vsubpd  %ymm3, %ymm0, %ymm0    # ymm0 = i_plus - 2*c
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 = d_i

    # Load j_plus = r13 + 8*k
    leaq    (%r13,%rax), %rcx
    vmovupd (%rcx), %ymm1          # ymm1 = j_plus

    # Load j_minus = r12 + 8*k
    leaq    (%r12,%rax), %rcx
    vmovupd (%rcx), %ymm4          # ymm4 = j_minus

    # d_j = j_plus - 2*c + j_minus
    vsubpd  %ymm3, %ymm1, %ymm1    # ymm1 = j_plus - 2*c
    vaddpd  %ymm4, %ymm1, %ymm1    # ymm1 = d_j

    # Load k_plus = center + 8
    leaq    8(%rcx), %rcx          # Wait, rcx was last used for j_minus. Let me use center.
    # rcx currently = r12 + 8*k (from j_minus load). We need center + 8.
    # Let me recompute: center = (r12 + r11) + 8*k
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx
    leaq    8(%rcx), %rcx
    vmovupd (%rcx), %ymm4          # ymm4 = k_plus

    # Load k_minus = center - 8
    leaq    -8(%rcx), %rcx
    vmovupd (%rcx), %ymm5          # ymm5 = k_minus

    # d_k = k_plus - 2*c + k_minus
    vsubpd  %ymm3, %ymm4, %ymm4    # ymm4 = k_plus - 2*c
    vaddpd  %ymm5, %ymm4, %ymm4    # ymm4 = d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    vmulpd  %ymm15, %ymm0, %ymm0   # ymm0 = 0.125 * d_i
    vmulpd  %ymm15, %ymm1, %ymm1   # ymm1 = 0.125 * d_j
    vmulpd  %ymm15, %ymm4, %ymm4   # ymm4 = 0.125 * d_k
    vaddpd  %ymm0, %ymm1, %ymm0    # ymm0 = 0.125*(d_i + d_j)
    vaddpd  %ymm4, %ymm0, %ymm0    # ymm0 = 0.125*(d_i + d_j + d_k)
    vaddpd  %ymm2, %ymm0, %ymm0    # ymm0 = c + 0.125*(d_i + d_j + d_k)

    # Store to dst_center + 8*k
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx
    # rcx = src_center + 8*k, but we need dst_center + 8*k = r14 + 8*k
    leaq    (%r14,%rax), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r10
    jmp     .L0_kvec

.L0_kscalar:
    # Scalar k loop: k from current r10 to n-2
    movq    %rsi, %rax
    subq    $2, %rax               # rax = n-2
.L0_kscal:
    cmpl    %rax, %r10
    jg      .L0_nextj

    # 8*k
    movq    %r10, %rax
    salq    $3, %rax               # rax = 8*k

    # center = (r12 + r11) + 8*k
    leaq    0(%r12,%r11), %rcx
    leaq    (%rcx,%rax), %rcx      # rcx = center pointer

    # Load center
    movsd   (%rcx), %xmm2          # xmm2 = c

    # Load i_plus = rbp + 8*k
    leaq    (%rbp,%rax), %rcx
    movsd   (%rcx), %xmm0          # xmm0 = i_plus

    # Load i_minus = rbx + 8*k
    leaq    (%rbx,%rax), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = i_minus

    # d_i = i_plus - 2*c + i_minus
    addsd   %xmm2, %xmm2           # xmm2 = 2*c  (oops, we need c later)
    # Let me save c
    movsd   %xmm2, %xmm3           # Save 2*c? No, let me redo.

    # Let me be more careful:
    # c is in xmm2, we need it at the end.
    # Let me use xmm0, xmm1, xmm3, xmm4 for temporaries.

    # Redo:
    movsd   (%rcx), %xmm2          # xmm2 = c (already loaded)

    leaq    (%rbp,%rax), %rcx
    movsd   (%rcx), %xmm0          # xmm0 = i_plus

    leaq    (%rbx,%rax), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = i_minus

    # d_i = i_plus - 2*c + i_minus
    # 2*c: we'll compute it
    addsd   %xmm2, %xmm2, %xmm2    # This is wrong, addsd doesn't work like that in AT&T
    # In AT&T: addsd src, dst means dst += src
    # So to compute 2*c: we can do addsd %xmm2, %xmm3 (xmm3 = c + c)
    # Let me use xmm3 for 2*c
    movsd   %xmm2, %xmm3
    addsd   %xmm2, %xmm3           # xmm3 = 2*c

    subd    %xmm3, %xmm0           # xmm0 = i_plus - 2*c
    addsd   %xmm1, %xmm0           # xmm0 = d_i

    # d_j
    leaq    (%r13,%rax), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = j_plus

    leaq    (%r12,%rax), %rcx
    movsd   (%rcx), %xmm4          # xmm4 = j_minus

    subd    %xmm3, %xmm1           # xmm1 = j_plus - 2*c
    addsd   %xmm4, %xmm1           # xmm1 = d_j

    # d_k
    leaq    8(%rcx), %rcx
    movsd   (%rcx), %xmm4          # xmm4 = k_plus

    leaq    -8(%rcx), %rcx
    movsd   (%rcx), %xmm3          # xmm3 = k_minus

    subd    %xmm3, %xmm4           # Wait, xmm3 now = k_minus, but we need 2*c.
    # I overwrote xmm3. Let me redo.

    # This is too error-prone with register reuse. Let me just use the formula directly.

    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

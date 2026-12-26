    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    movq    %rsi, %r14
    shlq    $3, %r14            # r14 = 8 * nj
    movq    %rdx, %r15
    shlq    $3, %r15            # r15 = 8 * nk

    # r13 = nj & -4
    movq    %rsi, %r13
    andq    $-4, %r13

    # ymm6 = broadcast(alpha) - we need alpha preserved
    movsd   %xmm0, %xmm6
    broadcastsd %xmm0, %ymm6    # ymm6 = [alpha, alpha, alpha, alpha]
    movsd   %xmm1, %xmm7
    broadcastsd %xmm1, %ymm7    # ymm7 = [beta, beta, beta, beta]

    # Outer loop
    movq    %rdi, %rax          # rax = remaining rows (using rax instead of rdi to preserve rdi? No, rdi is fine as counter)
    # Let's use: rdi = row counter (ni), rcx = C row ptr, r8 = A row ptr

.row_outer:
    # rcx points to current C row, r8 points to current A row
    # r12 = C row pointer (same as rcx, we'll use rcx directly)
    movq    %rcx, %r12

    # (a) Scale C row by beta
    xorl    %eax, %eax          # j = 0
.scale_vec:
    cmpq    %rax, %r13
    jge     .scale_vec_done
    vmovupd (%r12,%rax,8), %ymm3
    vfmul256pd %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .scale_vec
.scale_vec_done:
    movq    %r13, %rax          # j starts at r13
.scale_scalar:
    cmpq    %r14, %rax          # Wait, r14 is 8*nj, not nj. Use original nj.
    # We need nj. It's in... we overwrote rsi? No, rsi = nj still? We used rsi for r14 calc but rsi still holds nj.
    cmpq    %rsi, %rax
    jge     .k_loop
    mulsd   %xmm1, (%r12,%rax,8)
    addq    $1, %rax
    jmp     .scale_scalar

.k_loop:
    xorl    %r11d, %r11d        # k = 0
    movq    %r9, %r10           # r10 = B row pointer

.k_inner:
    cmpq    %rdx, %r11
    jge     .next_row

    # s = alpha * A[i][k]
    # Load A[i][k] = *(r8 + 8*k)
    # Compute s = alpha * A[i][k], broadcast to ymm2
    movsd   (%r8,%r11,8), %xmm3
    vfmulsd %xmm0, %xmm3, %xmm3  # Wait, xmm0 might be clobbered. Use ymm6 for alpha.
    # Actually xmm0 still has alpha? We used broadcastsd to ymm6 but xmm0 should still have alpha.
    # Let's be safe and use the scalar alpha from xmm0.
    mulsd   %xmm0, %xmm3          # xmm3 = alpha * A[i][k]
    broadcastsd %xmm3, %ymm2      # ymm2 = [s, s, s, s]

    # Vector part: j < r13, step 4
    xorl    %eax, %eax
.k_vec:
    cmpq    %rax, %r13
    jge     .k_vec_done
    # C[j..j+3] += ymm2 * B_row[j..j+3]
    vmovupd (%r10,%rax,8), %ymm4
    vfmul256pd %ymm2, %ymm4, %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .k_vec
.k_vec_done:
    # Scalar part
    movq    %r13, %rax
.k_scalar:
    cmpq    %rsi, %rax
    jge     .k_next
    mulsd   (%r10,%rax,8), %xmm3
    addsd   %xmm3, (%r12,%rax,8)
    addq    $1, %rax
    jmp     .k_scalar

.k_next:
    addq    %r14, %r10          # advance B row by 8*nj
    addq    $1, %r11
    jmp     .k_inner

.next_row:
    addq    %r14, %rcx          # next C row
    addq    %r15, %r8           # next A row
    decq    %rdi
    jnz     .row_outer

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

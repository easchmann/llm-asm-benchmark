    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta to xmm4 and xmm5
    vmovsd  %xmm0, %xmm4    # alpha
    vmovsd  %xmm1, %xmm5    # beta

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B

    # Save dimensions
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r15      # nk

    # Outer loop: i = 0 to ni-1
    xorl    %eax, %eax      # i = 0

i_loop:
    # Pointers:
    # C_row = C + i * nj * 8
    # A_row = A + i * nk * 8
    movq    %r12, %r11
    movq    %r13, %r10      # nj
    imulq   %r11, %r11, 8   # i * 8
    imulq   %r13, %r11      # i * nj * 8 (using r13=nj)
    # Actually let's recompute:
    # i * nj * 8 for C offset
    # i * nk * 8 for A offset
    movq    %rax, %r14
    imulq   %r13, %r14, 8   # r14 = i * nj * 8
    lea     (%rcx,%r14), %rbx   # C_row pointer

    movq    %rax, %r14
    imulq   %r15, %r14, 8   # r14 = i * nk * 8
    lea     (%r8,%r14), %r14   # A_row pointer (temp, will use for k loop)

    # Step 1: C_row *= beta
    # Vectorize: nj / 4 vectors, tail nj % 4
    movq    %r13, %r11
    shrq    $2, %r11        # r11 = nj / 4
    movq    %r13, %r10
    andq    $3, %r10        # r10 = nj % 4

    # Vector scale loop
    testq   %r11, %r11
    je      .Lscale_tail

.Lscale_vec:
    vmovupd (%rbx), %ymm0
    vbroadcastsd %xmm5, %ymm1
    vmulpd  %ymm0, %ymm1
    vmovupd %ymm1, (%rbx)
    addq    $32, %rbx
    decq    %r11
    jnz     .Lscale_vec

    # Tail
    jmp     .Lscale_tail_done

.Lscale_tail:
    testq   %r10, %r10
    je      .Lscale_tail_done

.Lscale_tail_loop:
    vmulsd  %xmm5, (%rbx)
    addq    $8, %rbx
    decq    %r10
    jnz     .Lscale_tail_loop

.Lscale_tail_done:
    # Now rbx has advanced past the row, reset for k loop
    # Recalculate C_row pointer
    movq    %rax, %r14
    imulq   %r13, %r14, 8
    lea     (%rcx,%r14), %rbx   # C_row pointer reset

    # Inner loop: k = 0 to nk-1
    xorl    %ecx, %ecx      # k = 0

k_loop:
    # Load A[i][k] and compute val = alpha * A[i][k]
    # A_row + k * 8
    movq    %rcx, %r14
    imulq   %r15, %r14, 8   # k * nk * 8... wait, A_row is at A + i*nk*8, then + k*8
    # Actually A_row pointer was set to A + i*nk*8. So A[i][k] = A_row + k*8
    movq    %rcx, %r14
    lea     (%r14,%rcx,8), %r14   # r14 = A_row + k*8... no wait, rcx is k
    # Let me fix: A_row is stored in... I didn't save it separately. Let me restructure.

    # Let me redo the k loop properly.
    # I need A_row = A + i*nk*8, and for each k, A[i][k] = A_row + k*8
    # B_row = B + k*nj*8

    # Recompute A_row base (it was in %r14 before but got clobbered)
    movq    %rax, %r11
    imulq   %r15, %r11, 8   # i * nk * 8
    lea     (%r8,%r11), %r11   # A_row base

    # A[i][k] address = A_row_base + k * 8
    # k is in %ecx
    movq    %rcx, %r14
    lea     (%r11,%r14,8), %r14   # A[i][k] address

    # Load A[i][k] into xmm2
    vmovsd  (%r14), %xmm2

    # Compute val = alpha * A[i][k]
    vmulpd  %xmm2, %xmm4    # %xmm2 = alpha * A[i][k]

    # B_row = B + k * nj * 8
    movq    %rcx, %r14
    imulq   %r13, %r14, 8   # k * nj * 8
    lea     (%r9,%r14), %r14   # B_row pointer

    # Now j loop: C[i][j] += val * B[k][j] for j = 0 to nj-1
    # C_row is in %rbx
    # B_row is in %r14

    # Vectorize: nj / 4 vectors, tail nj % 4
    movq    %r13, %r11
    shrq    $2, %r11        # nj / 4
    movq    %r13, %r10
    andq    $3, %r10        # nj % 4

    # Vector compute loop
    testq   %r11, %r11
    je      .Lcomp_tail

.Lcomp_vec:
    vmovupd (%rbx), %ymm0       # C[i][j..j+3]
    vmovupd (%r14), %ymm1       # B[k][j..j+3]
    vbroadcastsd %xmm2, %ymm3   # broadcast val
    vmulpd  %ymm1, %ymm3        # val * B[k][j..j+3]
    vaddpd  %ymm3, %ymm0        # C + val*B
    vmovupd %ymm0, (%rbx)       # store back
    addq    $32, %rbx
    addq    $32, %r14
    decq    %r11
    jnz     .Lcomp_vec

    # Tail
    jmp     .Lcomp_tail_done

.Lcomp_tail:
    testq   %r10, %r10
    je      .Lcomp_tail_done

.Lcomp_tail_loop:
    vmulsd  (%r14), %xmm2       # %xmm2 was val, now val * B[k][j]... wait
    # Hmm, %xmm2 holds val. Let me use a different register.
    # Actually I need: temp = val * B[k][j], then C[i][j] += temp
    # Let me load B into xmm3, multiply by val in xmm2, add to C
    vmovsd  (%r14), %xmm3       # B[k][j]
    vmulpd  %xmm2, %xmm3        # val * B[k][j]
    vaddsd  %xmm3, (%rbx)       # C[i][j] += val*B[k][j]
    addq    $8, %rbx
    addq    $8, %r14
    decq    %r10
    jnz     .Lcomp_tail_loop

.Lcomp_tail_done:
    # Next k
    incl    %ecx
    cmpq    %r15, %rcx
    jl      .Lk_loop_check
    # Wait, I used a label .Lk_loop_check but didn't define the loop back edge properly
    # Let me fix the k loop back edge

    # Actually the structure is wrong. Let me rewrite the k loop properly.

    jmp     .Lk_next

.Lk_loop_check:
    # This is getting messy. Let me rewrite more carefully.

    jmp     .Lnext_i

.Lk_next:
    # This approach is broken. Let me restart with cleaner structure.

    # I'll rewrite the whole function more carefully.

    # For now, let me just continue with what I have and fix the control flow.
    # The k loop should go back to k_loop if k < nk.

    # Since I messed up the labels, let me just output a clean version.

    .cfi_endproc

    # OK the above is a mess. Let me write a clean implementation from scratch in the final answer.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm

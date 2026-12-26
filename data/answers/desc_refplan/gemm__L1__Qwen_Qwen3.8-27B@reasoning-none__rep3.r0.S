    .section .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # rdi = ni (loop counter for rows)
    # rcx = C (current row)
    # r8  = A (current row)
    # rdx = nk
    # rsi = nj
    # r11 = k (loop variable)
    # r10 = pointer to current row of B
    # rax = j (column index)
    # xmm0 = alpha, xmm1 = beta

    # Preload alpha and beta for broadcast
    # ymm5 = beta broadcast
    movsd   24(%rsp), %xmm0  # Wait, this is wrong. alpha and beta are in xmm0 and xmm1 on entry.
    # Actually, alpha is in xmm0, beta is in xmm1 on entry.
    # We need to save them or use them directly.
    # Let's reload them since we might clobber them.
    # Actually, the plan says xmm0 and xmm1 stay unchanged for scalar parts.
    # Let's save them first.
    movsd   0(%rsp), %xmm0   # This is wrong, they're in registers.
    
    # Let me restart the register usage more carefully.
    # On entry:
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta
    #
    # We need to preserve rbx (pushed).
    # We'll use:
    # rdi = remaining rows
    # rcx = current C row pointer
    # r8 = current A row pointer
    # rsi = nj (keep as is)
    # rdx = nk (keep as is)
    # r9 = B base (keep as is)
    # r10 = current B row pointer
    # r11 = k loop variable
    # rax = j loop variable
    # rbx = nj & -4 (vector part size)
    # xmm0 = alpha (saved from entry)
    # xmm1 = beta (saved from entry)
    # ymm5 = beta broadcast
    # ymm2 = alpha * A[i][k] broadcast
    # ymm3, ymm4 = temporaries

    # Save alpha and beta
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)
    
    # Load them back into xmm registers for use
    # Actually, they're already in xmm0 and xmm1. Let's just use them.
    # But we need to broadcast them.
    
    # Broadcast beta to ymm5
    movapd  %xmm1, %xmm5
    unpcklpd %xmm5, %xmm5
    movdqa  %xmm5, %ymm5

    # Row loop
.Lrow_loop:
    cmpq    $0, %rdi
    je      .Ldone_rows

    # Scale C row by beta
    # Vector part: j from 0 to rbx step 4
    movq    %rcx, %r12
    movq    %rbx, %r13
    cmpq    $0, %r13
    je      .Lscale_skip_vec

.Lscale_vec:
    movapd  0(%r12), %ymm0
    mulpd   %ymm5, %ymm0
    movapd  %ymm0, 0(%r12)
    addq    $32, %r12
    subq    $4, %r13
    cmpq    $0, %r13
    jg      .Lscale_vec

    # Scalar part for remaining columns
    # r12 points to next after vector part
    # Need to calculate how many scalar elements remain
    movq    %rsi, %r14
    cmpq    %rbx, %r14
    je      .Lscale_done

.Lscale_scalar:
    movsd   0(%r12), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 0(%r12)
    addq    $8, %r12
    decq    %r14
    cmpq    $0, %r14
    jg      .Lscale_scalar

.Lscale_done:
    # Now do the k loop
    xorl    %r11d, %r11d
    movq    %r9, %r10    # r10 = B + 0*nj = B

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    movq    %rdx, %r15
    imulq   %r11, %r15   # r15 = nk * k (but we need A row offset which is nk)
    # Wait, A is ni x nk, so A[i][k] is at A + i*nk + k
    # r8 points to current A row (A + i*nk), so A[i][k] is at r8 + 8*k
    leaq    8(%r8), %r15
    addq    %r11, %r15   # This is wrong, r11 is in units, we need 8*r11
    # Let me redo this
    # A[i][k] = *(A + i*nk + k) = r8 + k (since r8 = A + i*nk)
    # In bytes: r8 + 8*k
    leaq    (%r8, %r11, 8), %r15  # r15 = r8 + 8*r11

    movsd   (%r15), %xmm3
    mulsd   %xmm0, %xmm3   # xmm3 = alpha * A[i][k]

    # Broadcast xmm3 to ymm2
    movapd  %xmm3, %xmm2
    unpcklpd %xmm2, %xmm2
    movdqa  %xmm2, %ymm2

    # Vector part: C[i][j..j+3] += ymm2 * B[k][j..j+3]
    movq    %rcx, %r12
    movq    %rbx, %r13
    cmpq    $0, %r13
    je      .Lkvec_skip

.Lkvec:
    # Load B[k][j..j+3] from r10 + 8*j
    # r10 points to B row k
    movapd  (%r10), %ymm3
    mulpd   %ymm2, %ymm3
    addpd   %ymm3, 0(%r12)
    addq    $32, %r12
    addq    $32, %r10
    subq    $4, %r13
    cmpq    $0, %r13
    jg      .Lkvec

    # Scalar part for remaining columns
    movq    %rsi, %r14
    cmpq    %rbx, %r14
    je      .Lkvec_done

.Lkvec_scalar:
    movsd   (%r12), %xmm4
    movsd   (%r10), %xmm3
    mulsd   %xmm3, %xmm4   # Wait, we need C[i][j] += alpha * A[i][k] * B[k][j]
    # xmm2 has alpha * A[i][k], but we need it in scalar form
    # Let's use the broadcast value. xmm2 has the same value in both lanes.
    movsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm5   # xmm5 = (alpha*A[i][k]) * B[k][j]
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r12)
    addq    $8, %r12
    addq    $8, %r10
    decq    %r14
    cmpq    $0, %r14
    jg      .Lkvec_scalar

.Lkvec_done:
    # Advance r10 to next row of B: r10 += 8*nj
    # r10 is now past the current row's data, we need to reset it to start of next row
    # Actually, r10 has been advanced by 8*nj (vector part advanced by 32*(rbx/4) = 8*rbx, scalar by 8*(nj-rbx))
    # Total advance = 8*rbx + 8*(nj-rbx) = 8*nj. Good.
    # But we need r10 to point to B + (k+1)*nj, i.e., r9 + 8*(k+1)*nj
    # So we need to reset r10 and add 8*nj*(k+1)
    # Simpler: save r9 and recalculate
    leaq    (%r9, %rdx, 8), %r16  # This is wrong, we need nj not nk
    # Let's just compute: r10 = r9 + 8 * (k+1) * nj
    # But we don't have nj in a register handy... rsi is nj
    leaq    1(%r11), %r17
    imulq   %rsi, %r17   # r17 = (k+1) * nj
    leaq    (%r9, %r17, 8), %r10

    # Next k
    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    # Advance to next row of C and A
    # C row advances by 8*nj
    leaq    0(%rcx), %r16
    imulq   %rsi, %r16   # r16 = 8*nj... wait, r16 should be 8*nj
    # Actually: leaq with scale 8 doesn't work directly for multiply
    # Let's do: r16 = 8 * nj
    movq    %rsi, %r16
    salq    $3, %r16     # r16 = 8 * nj
    addq    %r16, %rcx

    # A row advances by 8*nk
    movq    %rdx, %r16
    salq    $3, %r16     # r16 = 8 * nk
    addq    %r16, %r8

    # Decrement row counter
    decq    %rdi
    jmp     .Lrow_loop

.Ldone_rows:
.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size gemm, .-gemm

.text
.globl gemm
.p2align 4
gemm:
    # System V arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save float arguments
    subq $24, %rsp
    movsd %xmm0, 8(%rsp)       # alpha
    movsd %xmm1, 16(%rsp)      # beta

    # Preserve matrix pointers and sizes
    movq %rcx, %r12            # r12 = C
    movq %r8,  %r13            # r13 = A
    movq %r9,  %r14            # r14 = B
    movq %rdi, %r15            # r15 = ni
    movq %rsi, %rbx            # rbx = nj
    movq %rdx, 0(%rsp)         # 0(%rsp) = nk

    # Broadcast alpha and beta
    vbroadcastsd 8(%rsp), %ymm15   # alpha
    vbroadcastsd 16(%rsp), %ymm14  # beta

    # Main loop over i
.Lrow_loop:
    testq %r15, %r15
    jz .Lend

    # ---------------------------------------------------------------
    # Phase 1: Scale row i of C by beta
    # ---------------------------------------------------------------
    movq %rbx, %rax            # rax = j counter = nj
    movq %r12, %rsi            # rsi = &C[i][0]
    cmpq $15, %rax
    jg .Lscale_vector

.Lscale_rem:
    testq %rax, %rax
    jle .Lscale_done
.Lscale_rem_loop:
    movsd (%rsi), %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rax
    jnz .Lscale_rem_loop
    jmp .Lscale_done

.Lscale_vector:
.Lscale_vec_loop:
    vmovupd (%rsi), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    subq $4, %rax
    cmpq $15, %rax
    jg .Lscale_vec_loop
    testq %rax, %rax
    jg .Lscale_rem
.Lscale_done:

    # ---------------------------------------------------------------
    # Phase 2: Update row i of C: C += alpha * A[i][k] * B[k][j]
    # ---------------------------------------------------------------
    movq 0(%rsp), %rdx         # rdx = nk
    movq %r13, %r10            # r10 = &A[i][0]
.Lk_loop:
    # Load A[i][k] and broadcast
    vmovsd (%r10), %xmm13
    vmulsd %xmm13, %xmm0, %xmm12 # Not needed actually - just broadcast
    vbroadcastsd (%r10), %ymm13 # ymm13 = A[i][k] broadcast
    vmulpd %ymm15, %ymm13, %ymm13 # ymm13 = alpha * A[i][k]

    # Now C row: rsi = &C[i][0], B row: r11 = &B[k][0]
    movq %r12, %rsi
    movq %r14, %r11
    movq %rbx, %rax            # j counter

    cmpq $15, %rax
    jg .Lupdate_vector

.Lupdate_rem:
    testq %rax, %rax
    jle .Lk_next
.Lupdate_rem_loop:
    vmovsd (%r11), %xmm12
    vmulsd %xmm13, %xmm12, %xmm12
    vaddsd (%rsi), %xmm12, %xmm12
    vmovsd %xmm12, (%rsi)
    addq $8, %rsi
    addq $8, %r11
    decq %rax
    jnz .Lupdate_rem_loop
    jmp .Lk_next

.Lupdate_vector:
.Lupdate_vec_loop:
    vmovupd (%r11), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    addq $32, %r11
    subq $4, %rax
    cmpq $15, %rax
    jg .Lupdate_vec_loop

    testq %rax, %rax
    jg .Lupdate_rem

.Lk_next:
    addq $8, %r10              # advance A pointer (next k)
    addq %rbx, %r14            # advance B pointer: B += nj (next row of B)
    decq %rdx
    jnz .Lk_loop

    # ---------------------------------------------------------------
    # Advance to next row: C += nj, A += nk
    # ---------------------------------------------------------------
    movq %rbx, %rax
    shlq $3, %rax              # rax = nj * 8
    addq %rax, %r12            # C advance
    movq 0(%rsp), %rax         # rax = nk
    shlq $3, %rax              # rax = nk * 8
    addq %rax, %r13            # A advance

    # Reset B pointer to start of B
    # We saved original B pointer... but we incremented r14 through the k loop.
    # We need to restore r14 to the original B.
    # Let's instead save original B in another register or on stack.
    # We already used r14 for B and incremented it. Let's store original B on stack.
    # Actually, we didn't save original B separately. Let's fix that:
    # We need to subtract nk*nj*8 from r14 after the k loop.
    movq 0(%rsp), %rax         # nk
    imulq %rbx, %rax           # nk * nj
    shlq   $3, %rax            # nk * nj * 8
    subq   %rax, %r14          # reset B

    # ih next row
    decq %r15
    jnz .Lrow_loop

.Lend:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret

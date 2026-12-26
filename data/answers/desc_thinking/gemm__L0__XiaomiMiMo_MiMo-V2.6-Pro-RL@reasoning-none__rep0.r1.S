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

    # Save float arguments and sizes on stack
    # Layout: 0(%rsp)=nk, 8(%rsp)=alpha, 16(%rsp)=beta
    subq $24, %rsp
    movsd %xmm0, 8(%rsp)       # alpha
    movsd %xmm1, 16(%rsp)      # beta

    # Preserve matrix pointers and sizes in registers
    movq %rcx, %r12            # r12 = C (current row pointer)
    movq %r8,  %r13            # r13 = A (current row pointer)
    movq %r9,  %r14            # r14 = B (immutable base pointer)
    movq %rdi, %r15            # r15 = ni (row counter)
    movq %rsi, %rbx            # rbx = nj
    movq %rdx, 0(%rsp)         # 0(%rsp) = nk

    # Broadcast scalars
    vbroadcastsd 8(%rsp), %ymm15   # ymm15 = alpha
    vbroadcastsd 16(%rsp), %ymm14  # ymm14 = beta

    # Main loop over i
.Lrow_loop:
    testq %r15, %r15
    jz .Lend

    # ---------------------------------------------------------------
    # Phase 1: Scale row i of C by beta
    # ---------------------------------------------------------------
    movq %rbx, %rax            # rax = j counter = nj
    movq %r12, %rsi            # rsi = &C[i][0]
    
    # If nj <= 0 skip (should not happen per spec)
    testq %rax, %rax
    jle .Lscale_done

    # Handle tail (1-3 elements) first to keep alignment for AVX path
    # We'll just process everything with scalar then vector as needed.
    # Simpler: vector loop then scalar remainder.
    
.Lscale_vec:
    cmpq $4, %rax
    jl .Lscale_rem
    vmovupd (%rsi), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    subq $4, %rax
    jmp .Lscale_vec

.Lscale_rem:
    testq %rax, %rax
    jle .Lscale_done
.Lscale_rem_loop:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rax
    jnz .Lscale_rem_loop

.Lscale_done:

    # ---------------------------------------------------------------
    # Phase 2: Update row i of C: C += alpha * A[i][k] * B[k][j]
    # ---------------------------------------------------------------
    movq 0(%rsp), %rdx         # rdx = nk
    movq %r13, %r10            # r10 = &A[i][0]

.Lk_loop:
    # Load A[i][k], broadcast, multiply by alpha
    vbroadcastsd (%r10), %ymm13 # ymm13 = A[i][k] broadcast
    vmulpd %ymm15, %ymm13, %ymm13 # ymm13 = alpha * A[i][k]

    # Process j loop
    movq %r12, %rsi            # rsi = &C[i][0]
    movq %r14, %r11            # r11 = &B[k][0]
    movq %rbx, %rax            # rax = j counter = nj

.Lupdate_vec:
    cmpq $4, %rax
    jl .Lupdate_rem
    vmovupd (%r11), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq $32, %rsi
    addq $32, %r11
    subq $4, %rax
    jmp .Lupdate_vec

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

.Lk_next:
    addq $8, %r10              # advance A pointer (next k)
    leaq (%r14, %rbx, 8), %r14 # advance B pointer: B += nj doubles (next row of B)
    decq %rdx
    jnz .Lk_loop

    # ---------------------------------------------------------------
    # Advance to next row of C and A, reset B to start
    # ---------------------------------------------------------------
    leaq (%r12, %rbx, 8), %r12    # C advance by nj doubles
    movq 0(%rsp), %rax            # rax = nk
    leaq (%r13, %rax, 8), %r13    # A advance by nk doubles
    
    # Reset B pointer to original start
    movq 0(%rsp), %rax            # nk
    imulq %rbx, %rax              # nk * nj
    shlq   $3, %rax               # nk * nj * 8
    subq   %rax, %r14             # reset B

    # next row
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

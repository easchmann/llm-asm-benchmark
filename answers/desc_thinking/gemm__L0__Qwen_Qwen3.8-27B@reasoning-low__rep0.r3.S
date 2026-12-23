.code64
.globl gemm
.type gemm, @function
gemm:
    pushq   rbp
    pushq   rbx
    pushq   r10
    pushq   r11
    pushq   r12
    pushq   r13
    pushq   r14
    pushq   r15
    subq    $32, rsp

    movq    rdi, r14          # r14 = ni
    movq    rsi, r15          # r15 = nj
    movq    rdx, r11          # r11 = nk
    movq    rcx, r12          # r12 = C
    movq    r8, rbx           # rbx = A
    movq    r9, r13           # r13 = B

    movsd   xmm0, (%rsp)      # [rsp] = alpha
    movsd   xmm1, 8(%rsp)     # [rsp+8] = beta

    xorq    r10, r10          # i = 0

.Li_loop:
    cmpq    r14, r10
    jae     .Ldone

    # rsi = &C[i * nj]
    movq    r10, rax
    imulq   r15, rax
    lea     (rax*8, r12), rsi

    # Scale C[i,:] by beta
    movq    r15, r8
    shrq    $2, r8
    xorq    rdx, rdx
    vbroadcastsd 8(%rsp), ymm2

.Lscale_vec:
    testq   r8, r8
    jz      .Lscale_tail
    vmovupd (rdx, rsi), ymm3
    vmulpd  ymm2, ymm3, ymm3
    vmovupd ymm3, (rdx, rsi)
    addq    $32, rdx
    decq    r8
    jmp     .Lscale_vec

.Lscale_tail:
    movq    r15, r8
    andq    $3, r8
    testq   r8, r8
    jz      .Lscale_done
    movsd   8(%rsp), xmm3
    mulsd   (rdx, rsi), xmm3
    movsd   xmm3, (rdx, rsi)
    cmpq    $1, r8
    jbe     .Lscale_done
    movsd   8(%rsp), xmm3
    mulsd   8(rdx, rsi), xmm3
    movsd   xmm3, 8(rdx, rsi)
    cmpq    $2, r8
    jbe     .Lscale_done
    movsd   8(%rsp), xmm3
    mulsd   16(rdx, rsi), xmm3
    movsd   xmm3, 16(rdx, rsi)
.Lscale_done:

    # k loop
    xorq    rcx, rcx          # k = 0
.Lk_loop:
    cmpq    r11, rcx
    jae     .Lk_done

    # scalar = alpha * A[i, k]
    movq    r10, r8
    imulq   r11, r8
    addq    rcx, r8
    movsd   (r8*8, rbx), xmm2
    mulsd   (%rsp), xmm2
    movsd   xmm2, 16(%rsp)

    # rdi = &B[k * nj]
    movq    rcx, r8
    imulq   r15, r8
    lea     (r8*8, r13), rdi

    # Inner loop: C[i,j] += scalar * B[k,j]
    xorq    r9, r9
    movq    r15, r8
    shrq    $2, r8
    vbroadcastsd 16(%rsp), ymm3

.Linner_vec:
    testq   r8, r8
    jz      .Linner_tail
    vmovupd (r9, rsi), ymm4
    vmovupd (r9, rdi), ymm5
    vmulpd  ymm3, ymm5, ymm5
    vaddpd  ymm5, ymm4, ymm4
    vmovupd ymm4, (r9, rsi)
    addq    $32, r9
    decq    r8
    jmp     .Linner_vec

.Linner_tail:
    movq    r15, r8
    andq    $3, r8
    testq   r8, r8
    jz      .Linner_done
    movsd   (r9, rdi), xmm3
    mulsd   16(%rsp), xmm3
    addsd   xmm3, (r9, rsi)
    cmpq    $1, r8
    jbe     .Linner_done
    movsd   8(r9, rdi), xmm3
    mulsd   16(%rsp), xmm3
    addsd   xmm3, 8(r9, rsi)
    cmpq    $2, r8
    jbe     .Linner_done
    movsd   16(r9, rdi), xmm3
    mulsd   16(%rsp), xmm3
    addsd   xmm3, 16(r9, rsi)
.Linner_done:

    incq    rcx
    jmp     .Lk_loop
.Lk_done:

    incq    r10
    jmp     .Li_loop

.Ldone:
    addq    $32, rsp
    popq    r15
    popq    r14
    popq    r13
    popq    r12
    popq    r11
    popq    r10
    popq    rbx
    popq    rbp
    ret
.size gemm, .-gemm

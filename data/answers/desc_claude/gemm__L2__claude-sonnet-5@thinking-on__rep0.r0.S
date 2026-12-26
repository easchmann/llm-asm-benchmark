# gemm: C = alpha * A * B + beta * C
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Integer/pointer args (SysV): ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9
# FP args: alpha=xmm0, beta=xmm1

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov  %rdi, %rbx        # ni
    mov  %rsi, %r12        # nj
    mov  %rdx, %r13        # nk
    mov  %rcx, %r14        # pC = C (current row pointer, advances per i)
    mov  %r8,  %r15        # pA = A (current row pointer, advances per i)
    mov  %r9,  %rbp        # B  (base, constant)

    vbroadcastsd %xmm1, %ymm9    # beta broadcast
    vbroadcastsd %xmm0, %ymm8    # alpha broadcast (kept for reference; also use xmm0 scalar)

    mov  %r12, %r10
    shl  $3, %r10           # r10 = nj*8  (row stride for C and B, in bytes)
    mov  %r13, %r11
    shl  $3, %r11           # r11 = nk*8  (row stride for A, in bytes)

    xor  %rcx, %rcx         # i = 0

i_loop:
    cmp  %rcx, %rbx
    jle  i_loop_end          # if ni <= i, done

    # ---- scale C row i by beta: C[i,:] *= beta ----
    xor  %rdx, %rdx          # j = 0
scale_vec_loop:
    lea  4(%rdx), %rsi
    cmp  %rsi, %r12
    jl   scale_tail
    vmovupd (%r14,%rdx,8), %ymm2
    vmulpd  %ymm9, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)
    add  $4, %rdx
    jmp  scale_vec_loop
scale_tail:
    cmp  %rdx, %r12
    jle  scale_done
    movsd (%r14,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%rdx,8)
    inc  %rdx
    jmp  scale_tail
scale_done:

    # ---- k loop: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
    mov  %rbp, %r9           # pB = B
    xor  %r8, %r8            # k = 0
k_loop:
    cmp  %r8, %r13
    jle  k_loop_end

    movsd (%r15,%r8,8), %xmm2   # a = A[i,k]
    mulsd %xmm0, %xmm2          # aalpha = a * alpha
    vbroadcastsd %xmm2, %ymm10

    xor  %rdx, %rdx              # j = 0
j_vec_loop:
    lea  4(%rdx), %rsi
    cmp  %rsi, %r12
    jl   j_tail
    vmovupd (%r14,%rdx,8), %ymm3     # C chunk
    vmovupd (%r9,%rdx,8), %ymm4      # B chunk
    vmulpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r14,%rdx,8)
    add  $4, %rdx
    jmp  j_vec_loop
j_tail:
    cmp  %rdx, %r12
    jle  j_done
    movsd (%r14,%rdx,8), %xmm3
    movsd (%r9,%rdx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r14,%rdx,8)
    inc  %rdx
    jmp  j_tail
j_done:

    add  %r10, %r9            # pB += nj*8 (next row of B)
    inc  %r8
    jmp  k_loop
k_loop_end:

    add  %r10, %r14           # pC += nj*8 (next row of C)
    add  %r11, %r15           # pA += nk*8 (next row of A)
    inc  %rcx
    jmp  i_loop
i_loop_end:

    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemm, .-gemm

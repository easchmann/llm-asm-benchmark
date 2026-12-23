.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Args (System V x86-64):
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = A
#   rcx  = u1
#   r8   = v1
#   r9   = u2
#   [rsp+8]  = v2
#   [rsp+16] = w
#   [rsp+24] = x
#   [rsp+32] = y
#   [rsp+40] = z

gemver:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 40

    # Save alpha, beta to stack (16-byte aligned)
    movaps [rsp+0], xmm0
    movaps [rsp+16], xmm1

    # Register assignments
    mov    r12, rdi            # r12 = n
    mov    r13, rdx            # r13 = A
    mov    r14, rcx            # r14 = u1
    mov    r15, r8             # r15 = v1
    mov    rax, r9             # rax = u2
    mov    r10, [rsp+96]       # r10 = v2
    mov    r11, [rsp+104]      # r11 = w
    mov    rbx, [rsp+112]      # rbx = x
    mov    rcx, [rsp+120]      # rcx = y
    mov    r8,  [rsp+128]      # r8  = z

    # ============================================================
    # STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    test   r12, r12
    jz     .Lskip1

    mov    r9, r12
.Lstep1_outer:
    mov    rdi, r12
    sub    rdi, r9             # rdi = i
    imul   rdx, r12            # rdx = i*n
    lea    rsi, [r13 + rdx*8]  # rsi = &A[i][0]

    # Broadcast u1[i] and u2[i] into 256-bit registers
    movsd  xmm0, [r14 + rdi*8]
    movddup ymm0, xmm0
    movsd  xmm1, [rax + rdi*8]
    movddup ymm1, xmm1

    # Vector part: 8 doubles at a time
    mov    rdx, r12
    shr    rdx, 3
    shl    rdx, 3              # rdx = (n/8)*8
    mov    rbp, rdx
    shr    rbp, 3              # rbp = number of iterations
    xor    rdi, rdi            # rdi = element offset (0)

.Lstep1_vec:
    vmovupd ymm2, [r15 + rdi*8]
    vmovupd ymm3, [r10 + rdi*8]
    vmulpd  ymm2, ymm2, ymm0
    vmulpd  ymm3, ymm3, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm2, ymm2, [rsi]
    vmovupd [rsi], ymm2
    add     rsi, 64
    add     rdi, 8
    dec     rbp
    jnz     .Lstep1_vec

    # Scalar remainder
    mov    rbp, r12
    sub    rbp, rdx
.Lstep1_rem:
    test   rbp, rbp
    jz     .Lstep1_rem_done
    movsd  xmm2, [r15 + rdi*8]
    mulsd  xmm2, xmm0
    movsd  xmm3, [r10 + rdi*8]
    mulsd  xmm3, xmm1
    addsd  xmm2, xmm3
    addsd  xmm2, [rsi]
    movsd  [rsi], xmm2
    add    rsi, 8
    add    rdi, 8
    dec    rbp
    jmp    .Lstep1_rem
.Lstep1_rem_done:

    dec    r9
    jnz    .Lstep1_outer
.Lskip1:

    # ============================================================
    # STEP 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    test   r12, r12
    jz     .Lskip2

    mov    r10, r12
    imul   r10, 8              # r10 = stride (n*8 bytes)
    mov    r9, r12

.Lstep2_outer:
    mov    rdi, r12
    sub    rdi, r9             # rdi = i
    xorpd  xmm0, xmm0
    xorpd  xmm1, xmm1

    # rsi = &A[0*n + i] = A + i*8
    mov    rbp, rdi
    imul   rbp, 8
    lea    rsi, [r13 + rbp]
    lea    rdx, [rcx]          # rdx = &y[0]

    # Unroll by 2
    mov    rbp, r12
    shr    rbp, 1
.Lstep2_inner:
    movsd  xmm2, [rsi]
    mulsd  xmm2, [rdx]
    addsd  xmm0, xmm2
    movsd  xmm3, [rsi + r10]
    mulsd  xmm3, [rdx + 8]
    addsd  xmm1, xmm3
    add    rsi, r10
    add    rsi, r10
    add    rdx, 16
    dec    rbp
    jnz    .Lstep2_inner

    # Handle odd element
    test   r12, 1
    jz     .Lstep2_odd_done
    movsd  xmm2, [rsi]
    mulsd  xmm2, [rdx]
    addsd  xmm0, xmm2
.Lstep2_odd_done:

    addsd  xmm0, xmm1
    mulsd  xmm0, [rsp+16]      # * beta
    lea    rbp, [rbx + rdi*8]
    addsd  [rbp], xmm0

    dec    r9
    jnz    .Lstep2_outer
.Lskip2:

    # ============================================================
    # STEP 3: x[i] += z[i]
    # ============================================================
    test   r12, r12
    jz     .Lskip3

    # Vector part: 8 at a time
    mov    rdx, r12
    shr    rdx, 3
    shl    rdx, 3              # rdx = (n/8)*8
    mov    rbp, rdx
    shr    rbp, 3
    lea    rsi, [rbx]          # rsi = x
    lea    r9, [r8]            # r9 = z

.Lstep3_vec:
    vmovupd ymm0, [rsi]
    vaddpd  ymm0, ymm0, [r9]
    vmovupd [rsi], ymm0
    add     rsi, 64
    add     r9, 64
    dec     rbp
    jnz     .Lstep3_vec

    # Scalar remainder
    mov    rbp, r12
    sub    rbp, rdx
.Lstep3_rem:
    test   rbp, rbp
    jz     .Lskip3_rem
    addsd   [rsi], [r9]
    add     rsi, 8
    add     r9, 8
    dec     rbp
    jmp     .Lstep3_rem
.Lskip3_rem:
.Lskip3:

    # ============================================================
    # STEP 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    test   r12, r12
    jz     .Lskip4

    mov    r9, r12
.Lstep4_outer:
    mov    rdi, r12
    sub    rdi, r9             # rdi = i
    imul   rdx, r12            # rdx = i*n
    lea    rsi, [r13 + rdx*8]  # rsi = &A[i][0]

    xorpd  xmm0, xmm0
    xorpd  xmm1, xmm1
    xorpd  xmm2, xmm2
    xorpd  xmm3, xmm3

    # Vector part: 16 doubles per iteration (4 x 128-bit)
    mov    r10, r12
    shr    r10, 4
    shl    r10, 4              # r10 = (n/16)*16
    mov    rbp, r10
    shr    rbp, 4              # rbp = iterations
    lea    rdx, [rbx]          # rdx = x

.Lstep4_vec:
    movupd xmm4, [rsi]
    mulpd  xmm4, [rdx]
    addpd  xmm0, xmm4
    movupd xmm5, [rsi+32]
    mulpd  xmm5, [rdx+32]
    addpd  xmm1, xmm5
    movupd xmm6, [rsi+64]
    mulpd  xmm6, [rdx+64]
    addpd  xmm2, xmm6
    movupd xmm7, [rsi+96]
    mulpd  xmm7, [rdx+96]
    addpd  xmm3, xmm7
    add    rsi, 128
    add    rdx, 128
    dec    rbp
    jnz    .Lstep4_vec

    # Scalar remainder
    mov    rbp, r12
    sub    rbp, r10
.Lstep4_rem:
    test   rbp, rbp
    jz     .Lstep4_rem_done
    movsd  xmm4, [rsi]
    mulsd  xmm4, [rdx]
    addsd  xmm0, xmm4
    add    rsi, 8
    add    rdx, 8
    dec    rbp
    jmp    .Lstep4_rem
.Lstep4_rem_done:

    # Horizontal sum of 4 accumulators (4 x 64-bit = 256 bits total)
    addpd  xmm0, xmm1
    addpd  xmm2, xmm3
    addpd  xmm0, xmm2
    # xmm0 = [s0, s1, s2, s3] where s0..s3 are partial sums
    movsd  xmm1, xmm0
    psrldq xmm1, 32
    addsd  xmm0, xmm1
    # xmm0 = [s0+s2, s1+s3, ...]
    movsd  xmm1, xmm0
    psrldq xmm1, 16
    addsd  xmm0, xmm1
    # xmm0 low 64 bits = s0+s1+s2+s3

    mulsd  xmm0, [rsp+0]       # * alpha
    lea    rbp, [r11 + rdi*8]
    addsd  [rbp], xmm0

    dec    r9
    jnz    .Lstep4_outer
.Lskip4:

    # Epilogue
    add    rsp, 40
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.section .note.GNU-stack,"",@progbits

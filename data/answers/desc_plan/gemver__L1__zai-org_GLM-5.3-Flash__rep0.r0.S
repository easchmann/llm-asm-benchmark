# gemver — x86-64, GNU assembler, AT&T syntax, System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Argument registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: [entry+8] = w, [entry+16] = x,
#   [entry+24] = y, [entry+32] = z
#
# Uses AVX/AVX2 (VEX-encoded) only; no FMA, no AVX-512.

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8                  # realign rsp to 16

    # Load the four stack-passed pointers:
    #   w , x, y, z
    mov     r10, [rsp+64]           # r10 = w
    mov     r11, [rsp+72]           # r11 = x
    mov     rbx, [rsp+80]           # rbx = y
    mov     rbp, [rsp+88]           # rbp = z
    mov     r12, rsi                # r12 = A
    # rdi = n  (kept for the whole function)

    # Scalar constants: xmm14 low  = alpha, xmm13 low = beta
    # Vector constants: ymm14 = alpha^4, ymm13 = beta^4
    vbroadcastsd ymm14, xmm0
    vbroadcastsd ymm13, xmm1
    vmovsd  xmm14, xmm14, xmm0
    vmovsd  xmm13, xmm13, xmm1

    # Allocate temp t (n doubles) on the stack, size rounded to 32 bytes
    lea     rax, [rdi*8]
    add     rax, 31
    and     rax, -32
    sub     rsp, rax

# ---------------------------------------------------------------------
# Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]      for all i, j
# ---------------------------------------------------------------------
    xor     r13d, r13d              # i = 0
.L1_outer:
    mov     rax, r13
    imul    rax, rdi                # i*n
    shl     rax, 3                  # bytes
    lea     r14, [r12 + rax]        # r14 = A row i base

    vmovsd  xmm6, [rdx + r13*8]     # u1[i]
    vbroadcastsd ymm15, xmm6
    vmovsd  xmm7, [r8 + r13*8]      # u2[i]
    vbroadcastsd ymm12, xmm7

    mov     rax, rdi
    shr     rax, 2                  # nv = n >> 2 (full 4-element chunks)
    xor     r15d, r15d              # byte offset
    test    rax, rax
    jz      .L1_vskip
.L1_vec:
    vmovupd ymm0, [rcx + r15]       # v1[j..j+3]
    vmulpd  ymm0, ymm0, ymm15       # u1[i]*v1[j]
    vmovupd ymm1, [r9 + r15]        # v2[j..j+3]
    vmulpd  ymm1, ymm1, ymm12       # u2[i]*v2[j]
    vmovupd ymm2, [r14 + r15]       # A[i][j..j+3]
    vaddpd  ymm2, ymm2, ymm0        # A + u1[i]*v1[j]
    vaddpd  ymm2, ymm2, ymm1        # ... + u2[i]*v2[j]
    vmovupd [r14 + r15], ymm2
    add     r15, 32
    dec     rax
    jnz     .L1_vec
.L1_vskip:
    # scalar tail: j = 4*nv .. n-1
    mov     rax, rdi
    and     rax, 3
    jz      .L1_next
    mov     r15, rdi
    and     r15, -4
    shl     r15, 3
    add     rcx, r15                # v1 tail pointer
    add     r9, r15                 # v2 tail pointer
    add     r14, r15                # A row tail pointer
.L1_tail:
    vmovsd  xmm0, [rcx]
    vmulsd  xmm0, xmm0, xmm6        # u1[i]*v1[j]
    vmovsd  xmm1, [r9]
    vmulsd  xmm1, xmm1, xmm7        # u2[i]*v2[j]
    vmovsd  xmm2, [r14]
    vaddsd  xmm2, xmm2, xmm0
    vaddsd  xmm2, xmm2, xmm1
    vmovsd  [r14], xmm2
    add     rcx, 8
    add     r9, 8
    add     r14, 8
    dec     rax
    jnz     .L1_tail
.L1_next:
    inc     r13
    cmp     r13, rdi
    jl      .L1_outer

# ---------------------------------------------------------------------
# Zero the temp array t (n doubles)
# ---------------------------------------------------------------------
    mov     rax, rdi
    shr     rax, 2
    xor     r15d, r15d              # byte offset (also tail offset for later)
    vxorpd  ymm0, ymm0, ymm0
    test    rax, rax
    jz      .Lz_vskip
.Lz_vec:
    vmovupd [rsp + r15], ymm0
    add     r15, 32
    dec     rax
    jnz     .Lz_vec
.Lz_vskip:
    mov     rax, rdi
    and     rax, 3
    jz      .Lz_done
    vxorpd  xmm0, xmm0, xmm0
.Lz_tail:
    vmovsd  [rsp + r15], xmm0
    add     r15, 8
    dec     rax
    jnz     .Lz_tail
.Lz_done:

# ---------------------------------------------------------------------
# Phase 2a:  t[i] = sum_j A[j][i]*y[j]
#            (row-oriented accumulation into the contiguous temp t)
# ---------------------------------------------------------------------
    xor     r13d, r13d              # j = 0
.L2a_outer:
    mov     rax, r13
    imul    rax, rdi                # j*n
    shl     rax, 3
    lea     r14, [r12 + rax]        # r14 = A row j base
    vmovsd  xmm7, [rbx + r13*8]     # y[j]
    vbroadcastsd ymm15, xmm7

    mov     rax, rdi
    shr     rax, 2
    xor     r15d, r15d
    test    rax, rax
    jz      .L2a_vskip
.L2a_vec:
    vmovupd ymm1, [r14 + r15]       # A[j][i..i+3]
    vmulpd  ymm1, ymm1, ymm15       # A[j][i]*y[j]
    vmovupd ymm0, [rsp + r15]       # t[i..i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [rsp + r15], ymm0
    add     r15, 32
    dec     rax
    jnz     .L2a_vec
.L2a_vskip:
    # scalar tail: i = 4*nv .. n-1
    mov     rax, rdi
    and     rax, 3
    jz      .L2a_next
.L2a_tail:
    vmovsd  xmm1, [r14 + r15]
    vmulsd  xmm1, xmm1, xmm7        # A[j][i]*y[j]
    vaddsd  xmm1, xmm1, [rsp + r15]
    vmovsd  [rsp + r15], xmm1
    add     r15, 8
    dec     rax
    jnz     .L2a_tail
.L2a_next:
    inc     r13
    cmp     r13, rdi
    jl      .L2a_outer

# ---------------------------------------------------------------------
# Phase 2b/2c:  x[i] = (x[i] + beta*t[i]) + z[i]
# ---------------------------------------------------------------------
    mov     rax, rdi
    shr     rax, 2
    xor     r15d, r15d
    test    rax, rax
    jz      .L2b_vskip
.L2b_vec:
    vmovupd ymm0, [rsp + r15]       # t[i..i+3]
    vmulpd  ymm0, ymm0, ymm13       # beta*t
    vmovupd ymm1, [r11 + r15]       # x
    vaddpd  ymm1, ymm1, ymm0        # x + beta*t
    vaddpd  ymm1, ymm1, [rbp + r15] # ... + z
    vmovupd [r11 + r15], ymm1
    add     r15, 32
    dec     rax
    jnz     .L2b_vec
.L2b_vskip:
    mov     rax, rdi
    and     rax, 3
    jz      .L2b_done
.L2b_tail:
    vmovsd  xmm0, [rsp + r15]
    vmulsd  xmm0, xmm0, xmm13       # beta*t[i]
    vaddsd  xmm0, xmm0, [r11 + r15] # x + beta*t
    vaddsd  xmm0, xmm0, [rbp + r15] # ... + z
    vmovsd  [r11 + r15], xmm0
    add     r15, 8
    dec     rax
    jnz     .L2b_tail
.L2b_done:

# ---------------------------------------------------------------------
# Phase 3:  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
# ---------------------------------------------------------------------
    xor     r13d, r13d              # i = 0
.L3_outer:
    mov     rax, r13
    imul    rax, rdi                # i*n
    shl     rax, 3
    lea     r14, [r12 + rax]        # r14 = A row i base

    vxorpd  ymm2, ymm2, ymm2        # vector accumulator
    vxorpd  xmm3, xmm3, xmm3        # scalar tail accumulator

    mov     rax, rdi
    shr     rax, 2
    xor     r15d, r15d
    test    rax, rax
    jz      .L3_vskip
.L3_vec:
    vmovupd ymm0, [r14 + r15]       # A[i][j..j+3]
    vmovupd ymm1, [r11 + r15]       # x[j..j+3]
    vmulpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm0        # acc += A*x
    add     r15, 32
    dec     rax
    jnz     .L3_vec
.L3_vskip:
    mov     rax, rdi
    and     rax, 3
    jz      .L3_reduce
.L3_tail:
    vmovsd  xmm0, [r14 + r15]       # A[i][j]
    vmulsd  xmm0, xmm0, [r11 + r15] # * x[j]
    vaddsd  xmm3, xmm3, xmm0
    add     r15, 8
    dec     rax
    jnz     .L3_tail
.L3_reduce:
    # horizontal sum of ymm2 (4 lanes) into the low lane
    vextractf128 xmm0, ymm2, 1
    vaddpd  xmm0, xmm0, xmm2
    vhaddpd xmm0, xmm0, xmm0        # both lanes = full sum
    vaddsd  xmm0, xmm0, xmm3        # add tail sum
    vmulsd  xmm0, xmm0, xmm14       # alpha * sum
    vaddsd  xmm0, xmm0, [r10 + r13*8]  # w[i] + alpha*sum
    vmovsd  [r10 + r13*8], xmm0
    inc     r13
    cmp     r13, rdi
    jl      .L3_outer

# ---------------------------------------------------------------------
# Epilogue
# ---------------------------------------------------------------------
    lea     rax, [rdi*8]
    add     rax, 31
    and     rax, -32
    add     rsp, rax                # release temp block
    vzeroupper
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   gemver, .-gemver

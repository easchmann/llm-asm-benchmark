    .file   "gemver.S"
    .globl  gemver
    .type   gemver, @function
    .text

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV x86-64 calling convention:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = A
#   rsi  = u1
#   rbp  = v1
#   r12  = u2
#   r13  = v2
#   r14  = w
#   r15  = x
#   [rsp+8]  = y
#   [rsp+16] = z

gemver:
    # Prologue: save callee-saved registers
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15
    # After 5 pushes (40 bytes), rsp = orig_rsp - 40
    # y is at orig_rsp + 8 = rsp + 48
    # z is at orig_rsp + 16 = rsp + 56

    # Save y and z to caller-saved registers
    mov    r10, [rsp + 48]    # r10 = y
    mov    r11, [rsp + 56]    # r11 = z

    # Allocate local storage: 88 bytes
    # Total frame: 40 (pushes) + 88 = 128, which is 16-byte aligned
    sub    rsp, 88

    # Store all inputs to local stack variables
    # Layout:
    # [rsp+0]  = n
    # [rsp+8]  = A
    # [rsp+16] = u1
    # [rsp+24] = v1
    # [rsp+32] = u2
    # [rsp+40] = v2
    # [rsp+48] = w
    # [rsp+56] = x
    # [rsp+64] = alpha (double)

    mov    [rsp + 0], rdi                # n
    mov    [rsp + 8], rdx                # A
    mov    [rsp + 16], rsi               # u1
    mov    [rsp + 24], [rsp + 120]       # v1 (original rbp)
    mov    [rsp + 32], [rsp + 112]       # u2 (original r12)
    mov    [rsp + 40], [rsp + 104]       # v2 (original r13)
    mov    [rsp + 48], [rsp + 96]        # w (original r14)
    mov    [rsp + 56], [rsp + 88]        # x (original r15)
    movsd  [rsp + 64], xmm0              # alpha

    # =====================================================================
    # Phase 1: A += outer(u1, v1) + outer(u2, v2)
    # For each i: for each j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =====================================================================

    # Load pointers into working registers
    mov    rax, [rsp + 0]        # n
    mov    rbx, [rsp + 8]        # A
    mov    rcx, [rsp + 16]       # u1
    mov    rdx, [rsp + 24]       # v1
    mov    rsi, [rsp + 32]       # u2
    mov    rdi, [rsp + 40]       # v2

    xor    r8, r8                # i = 0
.s1_outer:
    cmp    r8, rax
    jge    .s1_done

    # Load u1[i] and u2[i]
    lea    r9, [rcx + r8*8]
    movsd  xmm2, [r9]
    lea    r9, [rsi + r8*8]
    movsd  xmm3, [r9]

    # Compute row offset: i * n * 8
    mov    r9, r8
    imul   r9, rax
    shl    r9, 3
    lea    r12, [rbx + r9]      # pointer to A[i*n]

    # Inner loop
    xor    r9, r9               # j = 0
.s1_inner:
    cmp    r9, rax
    jge    .s1_inner_done

    # Load v1[j] and v2[j]
    lea    r13, [rdx + r9*8]
    movsd  xmm4, [r13]
    lea    r14, [rdi + r9*8]
    movsd  xmm5, [r14]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd  xmm6, xmm2
    mulsd  xmm6, xmm4
    movsd  xmm7, xmm3
    mulsd  xmm7, xmm5
    addsd  xmm6, xmm7

    # A[i*n+j] += result
    lea    r15, [r12 + r9*8]
    addsd  [r15], xmm6

    inc    r9
    jmp    .s1_inner
.s1_inner_done:

    inc    r8
    jmp    .s1_outer
.s1_done:

    # =====================================================================
    # Phase 2: x += beta * (A^T * y) + z
    # For each i: dot = sum_j A[j*n+i] * y[j]
    #             x[i] += beta * dot + z[i]
    # =====================================================================

    mov    rax, [rsp + 0]        # n
    mov    rbx, [rsp + 8]        # A
    mov    rcx, [rsp + 56]       # x
    mov    rdx, r10              # y
    mov    rsi, r11              # z
    movsd  xmm0, xmm1            # beta

    xor    r8, r8                # i = 0
.s2_outer:
    cmp    r8, rax
    jge    .s2_done

    # Compute dot product: sum_j A[j*n+i] * y[j]
    pxor   xmm2, xmm2            # dot = 0

    # i * 8 (for accessing column i)
    mov    r9, r8
    shl    r9, 3                 # r9 = i * 8

    xor    r12, r12              # j = 0
.s2_inner:
    cmp    r12, rax
    jge    .s2_inner_done

    # A[j*n + i] is at offset (j*n + i) * 8 = j*n*8 + i*8
    mov    r13, r12
    imul   r13, rax
    shl    r13, 3
    lea    r14, [rbx + r13 + r9]
    movsd  xmm3, [r14]

    # y[j]
    lea    r15, [rdx + r12*8]
    movsd  xmm4, [r15]

    mulsd  xmm3, xmm4
    addsd  xmm2, xmm3

    inc    r12
    jmp    .s2_inner
.s2_inner_done:

    # x[i] += beta * dot + z[i]
    mulsd  xmm2, xmm0            # xmm2 = beta * dot
    lea    r13, [rcx + r8*8]
    addsd  xmm2, [r13]
    lea    r14, [rsi + r8*8]
    addsd  xmm2, [r14]
    movsd  [r13], xmm2

    inc    r8
    jmp    .s2_outer
.s2_done:

    # =====================================================================
    # Phase 3: w += alpha * (A * x)
    # For each i: dot = sum_j A[i*n+j] * x[j]
    #             w[i] += alpha * dot
    # =====================================================================

    mov    rax, [rsp + 0]        # n
    mov    rbx, [rsp + 8]        # A
    mov    rcx, [rsp + 48]       # w
    mov    rdx, [rsp + 56]       # x
    movsd  xmm0, [rsp + 64]      # alpha

    xor    r8, r8                # i = 0
.s3_outer:
    cmp    r8, rax
    jge    .s3_done

    # Row pointer: A + i*n*8
    mov    r9, r8
    imul   r9, rax
    shl    r9, 3
    lea    r12, [rbx + r9]

    pxor   xmm2, xmm2            # dot = 0

    xor    r9, r9                # j = 0
.s3_inner:
    cmp    r9, rax
    jge    .s3_inner_done

    # A[i*n+j]
    lea    r13, [r12 + r9*8]
    movsd  xmm3, [r13]

    # x[j]
    lea    r14, [rdx + r9*8]
    movsd  xmm4, [r14]

    mulsd  xmm3, xmm4
    addsd  xmm2, xmm3

    inc    r9
    jmp    .s3_inner
.s3_inner_done:

    # w[i] += alpha * dot
    mulsd  xmm2, xmm0
    lea    r13, [rcx + r8*8]
    addsd  xmm2, [r13]
    movsd  [r13], xmm2

    inc    r8
    jmp    .s3_outer
.s3_done:

    # Epilogue: restore callee-saved registers and return
    add    rsp, 88
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    ret

    .size gemver, .-gemver

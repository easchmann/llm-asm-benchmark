.text
.code64
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V ABI:
#   rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rcx=u1, r8=v1, r9=u2
#   [rsp+8]=v2, [rsp+16]=w, [rsp+24]=x, [rsp+32]=y, [rsp+40]=z

gemver:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 16

    # Save alpha/beta on stack
    movsd  [rsp], xmm0
    movsd  [rsp+8], xmm1

    # Map all arguments to callee-saved registers
    # Frame: 6 pushes (48) + sub 16 = 64 bytes from original rsp
    # Original [rsp+8]=v2 -> [rsp+72], [rsp+16]=w -> [rsp+80], etc.
    mov    r12, rdi              # r12 = n
    mov    r13, rdx              # r13 = A
    mov    r14, rcx              # r14 = u1
    mov    r15, r8               # r15 = v1
    mov    rbx,  r9              # rbx  = u2
    mov    rbp,  [rsp+72]       # rbp  = v2
    mov    r11,  [rsp+80]       # r11  = w
    mov    rdi,  [rsp+88]       # rdi  = x
    mov    r8,   [rsp+96]       # r8   = y
    mov    r9,   [rsp+104]      # r9   = z
    movsd  xmm6, [rsp]          # xmm6 = alpha
    movsd  xmm7, [rsp+8]        # xmm7 = beta

    # ================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]  for all i,j
    # ================================================================
    xor    r10, r10
.p1_outer:
    cmp    r10, r12
    jge    .phase2
    vmovsd  xmm0, [r14 + r10*8]   # xmm0 = u1[i]
    vmovsd  xmm1, [rbx + r10*8]   # xmm1 = u2[i]
    vpbroadcastsd ymm0, xmm0      # ymm0 = [u1[i]]*8
    vpbroadcastsd ymm1, xmm1      # ymm1 = [u2[i]]*8
    mov     rax, r10
    imul    rax, r12
    lea     rcx, [r13 + rax*8]   # rcx = &A[i*n]
    lea     rdx, [r15]           # rdx = &v1[0]
    lea     rsi, [rbp]           # rsi = &v2[0]
    mov     rax, r12
    shr     rax, 3               # rax = n/8
.p1_vec:
    test    rax, rax
    je      .p1_scalar
    vmovupd ymm2, [rdx]          # ymm2 = v1[k: k+7]
    vmulpd  ymm2, ymm0           # ymm2 = u1[i] * v1[k:k+7]
    vmovupd ymm3, [rsi]          # ymm3 = v2[k: k+7]
    vmulpd  ymm3, ymm1           # ymm3 = u2[i] * v2[k:k+7]
    vaddpd  ymm2, ymm3           # ymm2 = u1[i]*v1 + u2[i]*v2
    vaddpd  ymm2, [rcx]          # ymm2 = A[i][k:k+7] + ymm2
    vmovupd [rcx], ymm2          # store back
    add     rcx, 64
    add     rdx, 64
    add     rsi, 64
    dec     rax
    jmp     .p1_vec
.p1_scalar:
    mov     rax, r12
    and     rax, 7
.p1_scalar_loop:
    test    rax, rax
    je      .p1_done
    vmovsd  xmm2, [rdx]
    vmulsd  xmm2, xmm0           # xmm2 = u1[i] * v1[j]
    vmovsd  xmm3, [rsi]
    vmulsd  xmm3, xmm1           # xmm3 = u2[i] * v2[j]
    vaddsd  xmm2, xmm3           # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]
    vaddsd  xmm2, [rcx]          # xmm2 = A[i][j] + xmm2
    vmovsd  [rcx], xmm2
    add     rcx, 8
    add     rdx, 8
    add     rsi, 8
    dec     rax
    jmp     .p1_scalar_loop
.p1_done:
    inc     r10
    jmp     .p1_outer

    # ================================================================
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ================================================================
.phase2:
    xor    r10, r10              # r10 = column offset
.p2_group:
    cmp    r10, r12
    jge    .phase3
    mov    rax, r12
    sub    rax, r10
    cmp    rax, 8
    jb     .p2_tail
    # Process 8 columns at a time
    vpxor  ymm0, ymm0, ymm0     # accumulator = 0
    xor    rax, rax             # rax = j (row index)
.p2_inner:
    cmp    rax, r12
    jge    .p2_store
    vmovsd  xmm1, [r8 + rax*8]   # xmm1 = y[j]
    vpbroadcastsd ymm1, xmm1     # ymm1 = [y[j]]*8
    mov     rcx, rax
    imul    rcx, r12
    lea     rcx, [rcx*8 + r13 + r10*8]  # &A[j*n + r10]
    vmovupd ymm2, [rcx]          # ymm2 = A[j][r10..r10+7]
    vmulpd  ymm1, ymm2           # ymm1 = y[j] * A[j][r10..r10+7]
    vaddpd  ymm0, ymm1           # acc += y[j] * A[j][r10..r10+7]
    inc     rax
    jmp     .p2_inner
.p2_store:
    vpbroadcastsd ymm1, xmm7     # ymm1 = [beta]*8
    vmulpd  ymm1, ymm0           # ymm1 = beta * acc
    lea     rcx, [rdi + r10*8]   # rcx = &x[r10]
    vaddpd  ymm1, [rcx]          # ymm1 = x[r10..r10+7] + beta*acc
    vmovupd [rcx], ymm1          # store
    add     r10, 8
    jmp     .p2_group
.p2_tail:
    mov    rax, r10
.p2_tail_col:
    cmp    rax, r12
    jge    .phase3
    xorpd  xmm0, xmm0           # sum = 0
    xor    rcx, rcx             # rcx = j
.p2_tail_inner:
    cmp    rcx, r12
    jge    .p2_tail_store
    mov    rdx, rcx
    imul   rdx, r12
    lea    rdx, [rdx*8 + r13 + rax*8]  # &A[j*n + rax]
    vmovsd xmm1, [r8 + rcx*8]   # y[j]
    vmovsd xmm2, [rdx]          # A[j][rax]
    vmulsd xmm1, xmm2           # y[j] * A[j][rax]
    vaddsd xmm0, xmm1           # sum += y[j] * A[j][rax]
    inc    rcx
    jmp    .p2_tail_inner
.p2_tail_store:
    vmovsd xmm1, xmm7           # xmm1 = beta
    vmulsd xmm1, xmm0           # xmm1 = beta * sum
    vaddsd xmm1, [rdi + rax*8]  # xmm1 = x[rax] + beta*sum
    vmovsd [rdi + rax*8], xmm1  # store
    inc    rax
    jmp    .p2_tail_col

    # ================================================================
    # Phase 3: x[i] += z[i]
    # ================================================================
.phase3:
    mov    rax, r12
    shr    rax, 3
    xor    rcx, rcx
.p3_vec:
    test   rax, rax
    je     .p3_scalar
    vmovupd ymm0, [r9 + rcx]       # ymm0 = z[0:7]
    vaddpd  ymm0, [rdi + rcx]      # ymm0 = x[0:7] + z[0:7]
    vmovupd [rdi + rcx], ymm0      # store
    add    rcx, 64
    dec    rax
    jmp    .p3_vec
.p3_scalar:
    mov    rax, r12
    and    rax, 7
    mov    rcx, r12
    shr    rcx, 3
    shl    rcx, 3                  # rcx = (n/8)*8
.p3_scalar_loop:
    test   rax, rax
    je     .phase4
    vmovsd xmm0, [r9 + rcx*8]      # z[k]
    vaddsd xmm0, [rdi + rcx*8]     # x[k] + z[k]
    vmovsd [rdi + rcx*8], xmm0     # store
    inc    rcx
    dec    rax
    jmp    .p3_scalar_loop

    # ================================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ================================================================
.phase4:
    xor    r10, r10              # r10 = i (row)
.p4_outer:
    cmp    r10, r12
    jge    .epilogue
    mov    rax, r10
    imul   rax, r12
    lea    rcx, [r13 + rax*8]   # rcx = &A[i*n]
    vpxor  ymm0, ymm0, ymm0     # vector accumulator
    xorpd  xmm1, xmm1           # scalar accumulator for tail
    mov    rax, r12
    shr    rax, 3               # rax = n/8
    xor    rdx, rdx             # rdx = byte offset
.p4_inner:
    test   rax, rax
    je     .p4_tail
    vmovupd ymm2, [rcx + rdx]   # A[i][j..j+7]
    vmovupd ymm3, [rdi + rdx]   # x[j..j+7]
    vmulpd  ymm2, ymm3          # element-wise product
    vaddpd  ymm0, ymm2          # acc += product
    add     rdx, 64
    dec     rax
    jmp     .p4_inner
.p4_tail:
    mov    rax, r12
    and    rax, 7
.p4_tail_loop:
    test   rax, rax
    je     .p4_reduce
    vmovsd xmm2, [rcx + rdx]    # A[i][j]
    vmovsd xmm3, [rdi + rdx]    # x[j]
    vmulsd xmm2, xmm3           # product
    vaddsd xmm1, xmm2           # scalar_acc += product
    add    rdx, 8
    dec    rax
    jmp    .p4_tail_loop
.p4_reduce:
    # Reduce 8 doubles in ymm0 to scalar
    vextractf128 xmm2, ymm0, 1   # xmm2 = upper 4
    vaddpd  xmm2, xmm0           # xmm2 = [s0+s4, s1+s5, s2+s6, s3+s7]
    vshufpd xmm3, xmm2, xmm2, 1  # xmm3 = [s2+s6, s3+s7, s0+s4, s1+s5]
    vaddpd  xmm2, xmm3            # xmm2 = [s0+s2+s4+s6, s1+s3+s5+s7, ...]
    vshufpd xmm3, xmm2, xmm2, 1  # xmm3 = [s1+s3+s5+s7, s0+s2+s4+s6, ...]
    vaddpd  xmm2, xmm3            # xmm2 = [total, total, total, total]
    vaddsd  xmm2, xmm1            # xmm2[0] = total + scalar_tail
    vmulsd  xmm2, xmm6            # xmm2[0] = alpha * total
    vaddsd  xmm2, [r11 + r10*8]  # xmm2[0] = w[i] + alpha*total
    vmovsd  [r11 + r10*8], xmm2  # store
    inc    r10
    jmp    .p4_outer

.epilogue:
    vzeroupper
    add    rsp, 16
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size gemver, .-gemver

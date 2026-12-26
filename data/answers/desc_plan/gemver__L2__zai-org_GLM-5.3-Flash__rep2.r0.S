# void gemver(long n, double alpha, double beta, double *A,
#              const double *u1, const double *v1, const double *u2,
#              const double *v2, double *w, double *x,
#              const double *y, const double *z)
#
# Phase 1: A = A + u1*v1^T + u2*v2^T
# Phase 2: x = x + beta * A^T * y + z   (row-wise accumulation of A^T*y)
# Phase 3: w = w + alpha * A * x

    .text
    .globl  gemver
    .type   gemver, @function

# System V args:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   stack: w, x, y, z

gemver:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    # now: return address at rsp+48, stack args at rsp+56 .. rsp+88
    mov     rbx, [rsp+56]       # w
    mov     rbp, [rsp+64]       # x
    mov     r12, [rsp+72]       # y
    mov     r13, [rsp+80]       # z
    push    rcx                 # save v1 base on stack (rsp+0); rcx becomes scratch
    vmovapd xmm5, xmm0          # alpha
    vmovapd xmm6, xmm1          # beta

# ----------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ----------------------------------------------------------------
    xor     r14, r14            # i
.Lp1row:
    # row base of A: r15 = A + i*n*8
    mov     r15, r14
    imul    r15, rdi
    shl     r15, 3
    add     r15, rsi
    # broadcast u1[i], u2[i]
    vmovsd  xmm0, [rdx + r14*8]
    vbroadcastsd ymm4, xmm0
    vmovsd  xmm0, [r8 + r14*8]
    vbroadcastsd ymm5, xmm0
    # cursors: r15 = A row, r10 = v1, r11 = v2
    mov     r10, rcx            # rcx register still holds v1 here? no: reload below
    mov     r10, [rsp]          # v1 base  (correct source)
    mov     r11, r9             # v2 base
    # vector loop: 4 doubles per iteration
    mov     rax, rdi
    shr     rax, 2
    test    rax, rax
    jz      .Lp1vtail
.Lp1v:
    vmovupd ymm2, [r15]
    vfmadd231pd ymm2, ymm4, [r10]       # += u1[i]*v1[j]
    vfmadd231pd ymm2, ymm5, [r11]       # += u2[i]*v2[j]
    vmovupd [r15], ymm2
    add     r10, 32
    add     r11, 32
    add     r15, 32
    dec     rax
    jnz     .Lp1v
.Lp1vtail:
    mov     rcx, rdi
    and     rcx, 3
    test    rcx, rcx
    jz      .Lp1next
.Lp1t:
    vmovsd  xmm0, [r10]
    vmulsd  xmm0, xmm0, xmm4
    vmovsd  xmm1, [r11]
    vmulsd  xmm1, xmm1, xmm5
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, [r15]
    vmovsd  [r15], xmm0
    add     r10, 8
    add     r11, 8
    add     r15, 8
    dec     rcx
    jnz     .Lp1t
.Lp1next:
    add     r14, 1
    cmp     r14, rdi
    jl      .Lp1row

# ----------------------------------------------------------------
# Phase 2: x = x + beta * A^T * y   (accumulate row-wise), then x += z
# ----------------------------------------------------------------
    xor     r14, r14            # j
.Lp2row:
    # t = beta * y[j], broadcast
    vmovsd  xmm0, [r12 + r14*8]
    vmulsd  xmm0, xmm0, xmm6
    vbroadcastsd ymm0, xmm0
    # row base of A: r15 = A + j*n*8
    mov     r15, r14
    imul    r15, rdi
    shl     r15, 3
    add     r15, rsi
    mov     r10, rbp            # px = x base
    # vector loop
    mov     rax, rdi
    shr     rax, 2
    test    rax, rax
    jz      .Lp2vtail
.Lp2v:
    vmovupd ymm1, [r10]
    vfmadd231pd ymm1, ymm0, [r15]       # x[i] += t * A[j][i]
    vmovupd [r10], ymm1
    add     r10, 32
    add     r15, 32
    dec     rax
    jnz     .Lp2v
.Lp2vtail:
    mov     rcx, rdi
    and     rcx, 3
    test    rcx, rcx
    jz      .Lp2next
.Lp2t:
    vmovsd  xmm1, [r10]
    vmulsd  xmm2, xmm0, [r15]
    vaddsd  xmm1, xmm1, xmm2
    vmovsd  [r10], xmm1
    add     r10, 8
    add     r15, 8
    dec     rcx
    jnz     .Lp2t
.Lp2next:
    add     r14, 1
    cmp     r14, rdi
    jl      .Lp2row

    # x += z
    mov     r10, rbp
    mov     r11, r13
    mov     rax, rdi
    shr     rax, 2
    test    rax, rax
    jz      .Lzvtail
.Lzv:
    vmovupd ymm1, [r10]
    vaddpd  ymm1, ymm1, [r11]
    vmovupd [r10], ymm1
    add     r10, 32
    add     r11, 32
    dec     rax
    jnz     .Lzv
.Lzvtail:
    mov     rcx, rdi
    and     rcx, 3
    test    rcx, rcx
    jz      .Lzdone
.Lzt:
    vmovsd  xmm0, [r10]
    vaddsd  xmm0, xmm0, [r11]
    vmovsd  [r10], xmm0
    add     r10, 8
    add     r11, 8
    dec     rcx
    jnz     .Lzt
.Lzdone:

# ----------------------------------------------------------------
# Phase 3: w[i] += alpha * dot(A row i, x)
# ----------------------------------------------------------------
    xor     r14, r14            # i
.Lp3row:
    vxorpd  ymm0, ymm0, ymm0    # vector accumulator
    vxorpd  xmm1, xmm1, xmm1    # scalar-tail accumulator
    # row base of A: r15 = A + i*n*8
    mov     r15, r14
    imul    r15, rdi
    shl     r15, 3
    add     r15, rsi
    mov     r10, rbp            # px = x base (restarted every row)
    # vector loop
    mov     rax, rdi
    shr     rax, 2
    test    rax, rax
    jz      .Lp3vtail
.Lp3v:
    vmovupd ymm2, [r15]
    vfmadd231pd ymm0, ymm2, [r10]
    add     r15, 32
    add     r10, 32
    dec     rax
    jnz     .Lp3v
.Lp3vtail:
    mov     rcx, rdi
    and     rcx, 3
    test    rcx, rcx
    jz      .Lp3red
.Lp3t:
    vmovsd  xmm2, [r15]
    vmulsd  xmm2, xmm2, [r10]
    vaddsd  xmm1, xmm1, xmm2
    add     r15, 8
    add     r10, 8
    dec     rcx
    jnz     .Lp3t
.Lp3red:
    # horizontal reduction of ymm0
    vextractf128 xmm2, ymm0, 1
    vaddpd  xmm2, xmm2, xmm0
    vhaddpd xmm2, xmm2, xmm2
    vaddsd  xmm2, xmm2, xmm1
    vmulsd  xmm2, xmm2, xmm5    # * alpha
    vmovsd  xmm3, [rbx]
    vaddsd  xmm3, xmm3, xmm2
    vmovsd  [rbx], xmm3
    add     rbx, 8
    add     r14, 1
    cmp     r14, rdi
    jl      .Lp3row

    vzeroupper
    pop     rcx
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

    .size   gemver, .-gemver

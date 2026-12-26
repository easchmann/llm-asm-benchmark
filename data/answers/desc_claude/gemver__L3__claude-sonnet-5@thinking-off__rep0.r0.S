.text
.globl gemver
.type gemver,@function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack (at entry, before prologue): 0=ret, 8=w, 16=x, 24=y, 32=z

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r9              # save v2 temporarily (so we can load stack args before clobbering r9)
    subq    $8, %rsp         # keep 16-byte alignment (7 pushes so far = 56 bytes; +8 = 64)

    # stack offsets now: ret addr at 64, w at 72, x at 80, y at 88, z at 96
    movq    72(%rsp), %r11   # w
    movq    80(%rsp), %r12   # x
    movq    88(%rsp), %r13   # y
    movq    96(%rsp), %r14   # z (temporarily; will move later if needed)

    movq    %rdi, %rbx       # n
    movq    %rsi, %rbp       # A
    movq    %rdx, %r15       # u1
    movq    %rcx, %r10       # v1
    movq    %r8,  %rdx       # u2 -> rdx (free now, u1 arg done)
    movq    8(%rsp), %rcx    # restore v2 from saved slot into rcx

    # Now our register map:
    # rbx = n
    # rbp = A
    # r15 = u1
    # r10 = v1
    # rdx = u2
    # rcx = v2
    # r11 = w
    # r12 = x
    # r13 = y
    # r14 = z
    # xmm0 = alpha, xmm1 = beta  (still untouched)

    testq   %rbx, %rbx
    jle     .Lepilogue

    # broadcast alpha and beta into ymm registers reserved across the whole function
    vbroadcastsd %xmm0, %ymm14     # alpha broadcast
    vbroadcastsd %xmm1, %ymm15     # beta broadcast
    movsd   %xmm0, %xmm2           # keep scalar alpha in xmm2
    movsd   %xmm1, %xmm3           # keep scalar beta in xmm3

    #############################################################
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #############################################################
    xorq    %rsi, %rsi             # i = 0
.Lphase1_rowloop:
    cmpq    %rbx, %rsi
    jge     .Lphase2_init

    movsd   (%r15,%rsi,8), %xmm4   # u1[i]
    vbroadcastsd %xmm4, %ymm4
    movsd   (%rdx,%rsi,8), %xmm5   # u2[i]
    vbroadcastsd %xmm5, %ymm5

    movq    %rsi, %r8
    imulq   %rbx, %r8
    leaq    (%rbp,%r8,8), %r9      # r9 = &A[i*n]

    xorq    %rdi, %rdi             # j = 0
.Lphase1_colloop:
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lphase1_tail

    vmovupd (%r10,%rdi,8), %ymm6   # v1[j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm7   # v2[j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm8    # u1[i]*v1[j..]
    vmulpd  %ymm5, %ymm7, %ymm9    # u2[i]*v2[j..]
    vaddpd  %ymm8, %ymm9, %ymm8
    vmovupd (%r9,%rdi,8), %ymm10
    vaddpd  %ymm10, %ymm8, %ymm10
    vmovupd %ymm10, (%r9,%rdi,8)

    addq    $4, %rdi
    jmp     .Lphase1_colloop

.Lphase1_tail:
    cmpq    %rbx, %rdi
    jge     .Lphase1_rownext

    movsd   (%r10,%rdi,8), %xmm6
    movsd   (%rcx,%rdi,8), %xmm7
    mulsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   (%r9,%rdi,8), %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm10, (%r9,%rdi,8)

    incq    %rdi
    jmp     .Lphase1_tail

.Lphase1_rownext:
    incq    %rsi
    jmp     .Lphase1_rowloop

    #############################################################
    # Phase 2: x[i] += beta * sum_j(A[j][i]*y[j]) + z[i]
    # Implemented as: for each row j, for each i: x[i] += beta*A[j][i]*y[j]
    # then add z at the end (separate pass), to keep memory access
    # to A row-major/contiguous.
    #############################################################
.Lphase2_init:
    # zero-init a temp accumulation directly into x? We must add to x's
    # existing value exactly once, then add z once. We'll accumulate the
    # matrix-vector product into x directly (x already holds its initial
    # value), applying beta*A[j][i]*y[j] increments for every j, and
    # add z[i] in a final separate pass.

    xorq    %rsi, %rsi             # j = 0
.Lphase2_rowloop:
    cmpq    %rbx, %rsi
    jge     .Lphase2_addz

    movsd   (%r13,%rsi,8), %xmm4   # y[j]
    mulsd   %xmm3, %xmm4           # beta*y[j]  (scalar)
    vbroadcastsd %xmm4, %ymm4      # broadcast beta*y[j]

    movq    %rsi, %r8
    imulq   %rbx, %r8
    leaq    (%rbp,%r8,8), %r9      # r9 = &A[j*n]

    xorq    %rdi, %rdi             # i = 0
.Lphase2_colloop:
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lphase2_tail

    vmovupd (%r9,%rdi,8), %ymm6        # A[j][i..i+3]
    vmulpd  %ymm4, %ymm6, %ymm6        # beta*y[j]*A[j][i..i+3]
    vmovupd (%r12,%rdi,8), %ymm7       # x[i..i+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rdi,8)

    addq    $4, %rdi
    jmp     .Lphase2_colloop

.Lphase2_tail:
    cmpq    %rbx, %rdi
    jge     .Lphase2_rownext

    movsd   (%r9,%rdi,8), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   (%r12,%rdi,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Lphase2_tail

.Lphase2_rownext:
    incq    %rsi
    jmp     .Lphase2_rowloop

.Lphase2_addz:
    xorq    %rdi, %rdi
.Lphase2_zloop:
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lphase2_ztail

    vmovupd (%r14,%rdi,8), %ymm6
    vmovupd (%r12,%rdi,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rdi,8)

    addq    $4, %rdi
    jmp     .Lphase2_zloop

.Lphase2_ztail:
    cmpq    %rbx, %rdi
    jge     .Lphase3_init

    movsd   (%r14,%rdi,8), %xmm6
    movsd   (%r12,%rdi,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Lphase2_ztail

    #############################################################
    # Phase 3: w[i] += alpha * sum_j(A[i][j]*x[j])
    #############################################################
.Lphase3_init:
    xorq    %rsi, %rsi             # i = 0
.Lphase3_rowloop:
    cmpq    %rbx, %rsi
    jge     .Lepilogue

    movq    %rsi, %r8
    imulq   %rbx, %r8
    leaq    (%rbp,%r8,8), %r9      # r9 = &A[i*n]

    vxorpd  %ymm8, %ymm8, %ymm8    # accumulator vector (4 lanes)
    xorq    %rdi, %rdi             # j = 0
.Lphase3_colloop:
    movq    %rbx, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .Lphase3_tailsetup

    vmovupd (%r9,%rdi,8), %ymm6        # A[i][j..j+3]
    vmovupd (%r12,%rdi,8), %ymm7       # x[j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm6
    vaddpd  %ymm6, %ymm8, %ymm8

    addq    $4, %rdi
    jmp     .Lphase3_colloop

.Lphase3_tailsetup:
    # horizontal sum of ymm8 into xmm9 (scalar double)
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vhaddpd %xmm8, %xmm8, %xmm8
    # xmm8 low qword now has the partial sum

.Lphase3_tail:
    cmpq    %rbx, %rdi
    jge     .Lphase3_store

    movsd   (%r9,%rdi,8), %xmm6
    movsd   (%r12,%rdi,8), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm8

    incq    %rdi
    jmp     .Lphase3_tail

.Lphase3_store:
    mulsd   %xmm2, %xmm8           # alpha * sum
    movsd   (%r11,%rsi,8), %xmm9   # w[i]
    addsd   %xmm8, %xmm9
    movsd   %xmm9, (%r11,%rsi,8)

    incq    %rsi
    jmp     .Lphase3_rowloop

.Lepilogue:
    addq    $8, %rsp
    pop     %r9
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size gemver,.-gemver

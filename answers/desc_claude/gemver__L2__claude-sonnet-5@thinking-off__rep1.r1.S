.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV x86-64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
#              r8=u2, r9=v2, stack: w, x, y, z
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes = 48 bytes. Entry rsp % 16 == 8 (return addr pushed by call),
    # so after 6 pushes rsp % 16 == 8 - 48 mod 16 == 8.
    # Stack args from caller are at entry_rsp + 8 (w), +16 (x), +24 (y), +32 (z).
    # Relative to current rsp (after 6 pushes = 48 bytes below entry rsp):
    #   w at 48+8=56, x at 48+16=64, y at 48+24=72, z at 48+32=80
    movq    56(%rsp), %r10         # w
    movq    64(%rsp), %r11         # x
    movq    72(%rsp), %rax         # y
    movq    80(%rsp), %rcx_save_unused  # placeholder, fixed below

    # (above two lines replaced properly below; keep simple sequential loads)
    .if 0
    .endif

    sub     $112, %rsp
    movq    %rsp, %rbp             # rbp = frame base pointer (dedicated)

    # Frame layout (offset from rbp):
    #  0: n
    #  8: alpha
    # 16: beta
    # 24: A
    # 32: u1
    # 40: v1
    # 48: u2
    # 56: v2
    # 64: w
    # 72: x
    # 80: y
    # 88: z
    # 96: t  (temp buffer base pointer, filled in later)

    movq    %rdi, 0(%rbp)
    movsd   %xmm0, 8(%rbp)
    movsd   %xmm1, 16(%rbp)
    movq    %rsi, 24(%rbp)
    movq    %rdx, 32(%rbp)
    movq    %rcx, 40(%rbp)
    movq    %r8,  48(%rbp)
    movq    %r9,  56(%rbp)

    movq    %r10, 64(%rbp)         # w
    movq    %r11, 72(%rbp)         # x
    movq    %rax, 80(%rbp)         # y
    # z: reload from stack at the correct offset (we subtracted 112 after
    # loading, so %rsp changed; recompute via rbp-relative original rsp)
    # original rsp (before sub $112) = rbp + 112
    movq    112+80(%rbp), %rax     # z was at offset 80 from rsp before sub
    movq    %rax, 88(%rbp)         # z

    movq    0(%rbp), %r15          # n
    testq   %r15, %r15
    jle     .Lfn_end

    # Allocate VLA temp buffer for n doubles (rounded up to 32 bytes),
    # used to accumulate A^T * y column sums.
    movq    %r15, %rax
    shlq    $3, %rax               # n*8
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp
    movq    %rsp, 96(%rbp)         # store t pointer in frame

    #################################################################
    # Step 1: A = A + u1*v1^T + u2*v2^T
    #################################################################
    movq    24(%rbp), %r12         # A
    movq    32(%rbp), %r13         # u1
    movq    48(%rbp), %r14         # u2
    # v1, v2 loaded per use from frame (40(%rbp), 56(%rbp))

    xorq    %rbx, %rbx             # i = 0
.Ls1_row:
    cmpq    %r15, %rbx
    jge     .Ls1_done

    vmovsd  (%r13,%rbx,8), %xmm2   # u1[i]
    vmovsd  (%r14,%rbx,8), %xmm3   # u2[i]
    vmovddup %xmm2, %xmm2
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rsi    # &A[i*n]

    movq    40(%rbp), %rcx         # v1
    movq    56(%rbp), %rdx         # v2

    xorq    %rax, %rax             # j = 0
.Ls1_col4:
    movq    %r15, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .Ls1_col_tail

    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd (%rdx,%rax,8), %ymm6
    vmulpd  %ymm2, %ymm5, %ymm5
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm4
    vmovupd %ymm4, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .Ls1_col4

.Ls1_col_tail:
    cmpq    %r15, %rax
    jge     .Ls1_row_end

    vmovsd  (%rsi,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm4
    vmovsd  %xmm4, (%rsi,%rax,8)

    incq    %rax
    jmp     .Ls1_col_tail

.Ls1_row_end:
    incq    %rbx
    jmp     .Ls1_row
.Ls1_done:

    #################################################################
    # Step 2: x = x + beta * (A^T * y) + z
    # Compute t[j] = sum_i A[i,j]*y[i]  (t zero-initialized),
    # then x[j] = x[j] + beta*t[j] + z[j]
    #################################################################
    movq    96(%rbp), %r12         # t
    # zero t
    xorq    %rbx, %rbx
.Lt_zero4:
    movq    %r15, %r9
    subq    %rbx, %r9
    cmpq    $4, %r9
    jl      .Lt_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rbx,8)
    addq    $4, %rbx
    jmp     .Lt_zero4
.Lt_zero_tail:
    cmpq    %r15, %rbx
    jge     .Lt_zero_done
    xorpd   %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rbx,8)
    incq    %rbx
    jmp     .Lt_zero_tail
.Lt_zero_done:

    movq    24(%rbp), %r13         # A
    movq    80(%rbp), %r14         # y

    xorq    %rbx, %rbx             # i = 0
.Ls2_row:
    cmpq    %r15, %rbx
    jge     .Ls2_done

    vmovsd  (%r14,%rbx,8), %xmm2   # y[i]
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax,8), %rsi    # &A[i*n]

    xorq    %rax, %rax             # j = 0
.Ls2_col4:
    movq    %r15, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .Ls2_col_tail

    vmovupd (%rsi,%rax,8), %ymm4       # A[i, j..j+3]
    vmovupd (%r12,%rax,8), %ymm5       # t[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)

    addq    $4, %rax
    jmp     .Ls2_col4

.Ls2_col_tail:
    cmpq    %r15, %rax
    jge     .Ls2_row_end

    vmovsd  (%rsi,%rax,8), %xmm4
    vmovsd  (%r12,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)

    incq    %rax
    jmp     .Ls2_col_tail

.Ls2_row_end:
    incq    %rbx
    jmp     .Ls2_row
.Ls2_done:

    # x = x + beta*t + z
    movsd   16(%rbp), %xmm0         # beta
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # broadcast beta

    movq    72(%rbp), %r13          # x
    movq    88(%rbp), %r14          # z

    xorq    %rbx, %rbx
.Ls2b_v4:
    movq    %r15, %r9
    subq    %rbx, %r9
    cmpq    $4, %r9
    jl      .Ls2b_tail

    vmovupd (%r13,%rbx,8), %ymm4       # x[j..j+3]
    vmovupd (%r12,%rbx,8), %ymm5       # t[j..j+3]
    vmovupd (%r14,%rbx,8), %ymm6       # z[j..j+3]
    vmulpd  %ymm0, %ymm5, %ymm5        # beta*t
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm4
    vmovupd %ymm4, (%r13,%rbx,8)

    addq    $4, %rbx
    jmp     .Ls2b_v4

.Ls2b_tail:
    cmpq    %r15, %rbx
    jge     .Ls2b_done

    vmovsd  (%r13,%rbx,8), %xmm4
    vmovsd  (%r12,%rbx,8), %xmm5
    vmovsd  (%r14,%rbx,8), %xmm6
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm4
    vmovsd  %xmm4, (%r13,%rbx,8)

    incq    %rbx
    jmp     .Ls2b_tail
.Ls2b_done:

    #################################################################
    # Step 3: w = w + alpha * A * x
    # For each row i: w[i] += alpha * sum_j A[i,j]*x[j]
    #################################################################
    movsd   8(%rbp), %xmm1           # alpha (scalar form kept)

    movq    24(%rbp), %r12           # A
    movq    72(%rbp), %r13           # x (already updated)
    movq    64(%rbp), %r14           # w

    xorq    %rbx, %rbx               # i = 0
.Ls3_row:
    cmpq    %r15, %rbx
    jge     .Ls3_done

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rsi      # &A[i*n]

    vxorpd  %ymm4, %ymm4, %ymm4      # acc vector = 0
    xorq    %rax, %rax               # j = 0
.Ls3_col4:
    movq    %r15, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jl      .Ls3_col_reduce

    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd (%r13,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm4

    addq    $4, %rax
    jmp     .Ls3_col4

.Ls3_col_reduce:
    # Horizontal sum of ymm4 into xmm4 (scalar)
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4       # xmm4[0] = sum of 2 remaining

.Ls3_col_tail:
    cmpq    %r15, %rax
    jge     .Ls3_row_fin

    vmovsd  (%rsi,%rax,8), %xmm5
    vmovsd  (%r13,%rax,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4

    incq    %rax
    jmp     .Ls3_col_tail

.Ls3_row_fin:
    # w[i] += alpha * xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  (%r14,%rbx,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rbx,8)

    incq    %rbx
    jmp     .Ls3_row
.Ls3_done:

.Lfn_end:
    movq    %rbp, %rsp              # discard VLA and frame (rbp = frame base after fixed sub)
    add     $112, %rsp              # undo the fixed-frame sub (restore to post-pushes rsp)
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size gemver, .-gemver

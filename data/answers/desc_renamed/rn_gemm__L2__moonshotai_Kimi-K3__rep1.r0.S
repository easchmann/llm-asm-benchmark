    .text
    .globl  blend_product
    .type   blend_product, @function
#
# void blend_product(double *P, const double *U, double s, const double *V,
#                    long rows, double t, long cols, long inner)
#
# System V AMD64 argument registers:
#   rdi  = P
#   rsi  = U
#   xmm0 = s
#   rdx  = V
#   rcx  = rows
#   xmm1 = t
#   r8   = cols
#   r9   = inner
#
# Column-major storage: element (i,j) of a matrix with r rows is at j*r + i.
# Computes P = s*(U*V) + t*P one column of P at a time:
#   P(:,j) = t*P(:,j) + s * sum_k U(:,k) * V(k,j)
#
blend_product:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm14        # ymm14 = {s,s,s,s}
    vbroadcastsd %xmm1, %ymm15        # ymm15 = {t,t,t,t}

    movq    %rdi, %r11                # r11 = &P(0,j)
    movq    %rdx, %r12                # r12 = &V(0,j)

    movq    %rcx, %r13
    andq    $-8, %r13                 # rows & ~7 : limit for 8-wide blocks
    movq    %rcx, %rdx
    andq    $-4, %rdx                 # rows & ~3 : limit for one 4-wide block
    movq    %rcx, %r15
    shlq    $3, %r15                  # rows*8  : byte stride of U/P columns
    movq    %r9, %rbp
    shlq    $3, %rbp                  # inner*8 : byte stride of V columns

    xorq    %r10, %r10                # j = 0
.Lcolumn_loop:
    cmpq    %r8, %r10
    jge     .Ldone

    xorq    %rbx, %rbx                # i = 0

    # ---------------- 8 rows per iteration ----------------
.Li8_loop:
    cmpq    %r13, %rbx
    jge     .Li4_block

    leaq    (%rsi,%rbx,8), %r14       # &U(i,0)
    vxorpd  %ymm12, %ymm12, %ymm12    # acc for rows i..i+3
    vxorpd  %ymm11, %ymm11, %ymm11    # acc for rows i+4..i+7
    xorq    %rax, %rax                # k = 0
.Li8_k:
    vbroadcastsd (%r12,%rax,8), %ymm13   # V(k,j) in all lanes
    vmovupd (%r14), %ymm4             # U(i..i+3,k)
    vmovupd 32(%r14), %ymm5           # U(i+4..i+7,k)
    vmulpd %ymm4, %ymm13, %ymm4
    vmulpd %ymm5, %ymm13, %ymm5
    vaddpd %ymm4, %ymm12, %ymm12
    vaddpd %ymm5, %ymm11, %ymm11
    addq    %r15, %r14                # next U column
    incq    %rax
    cmpq    %r9, %rax
    jl      .Li8_k

    # P(i..i+7,j) = s*acc + t*P(i..i+7,j)
    vmovupd (%r11,%rbx,8), %ymm3
    vmulpd  %ymm12, %ymm14, %ymm2     # s*acc
    vmulpd  %ymm3, %ymm15, %ymm3      # t*P
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rbx,8)

    vmovupd 32(%r11,%rbx,8), %ymm3
    vmulpd  %ymm11, %ymm14, %ymm2
    vmulpd  %ymm3, %ymm15, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 32(%r11,%rbx,8)

    addq    $8, %rbx
    jmp     .Li8_loop

    # ---------------- one 4-row block if needed ----------------
.Li4_block:
    cmpq    %rdx, %rbx
    jge     .Lrem_loop

    leaq    (%rsi,%rbx,8), %r14
    vxorpd  %ymm12, %ymm12, %ymm12
    xorq    %rax, %rax                # k = 0
.Li4_k:
    vbroadcastsd (%r12,%rax,8), %ymm13
    vmovupd (%r14), %ymm4
    vmulpd %ymm4, %ymm13, %ymm4
    vaddpd %ymm4, %ymm12, %ymm12
    addq    %r15, %r14
    incq    %rax
    cmpq    %r9, %rax
    jl      .Li4_k

    vmovupd (%r11,%rbx,8), %ymm3
    vmulpd  %ymm12, %ymm14, %ymm2
    vmulpd  %ymm3, %ymm15, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rbx,8)

    addq    $4, %rbx

    # ---------------- remaining 0..3 rows, scalar ----------------
.Lrem_loop:
    cmpq    %rcx, %rbx
    jge     .Lnext_col

    leaq    (%rsi,%rbx,8), %r14
    vxorpd  %xmm12, %xmm12, %xmm12
    xorq    %rax, %rax                # k = 0
.Lrem_k:
    vmovsd  (%r12,%rax,8), %xmm13     # V(k,j)
    vmovsd  (%r14), %xmm4             # U(i,k)
    vmulsd  %xmm4, %xmm13, %xmm4
    vaddsd  %xmm4, %xmm12, %xmm12
    addq    %r15, %r14
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lrem_k

    vmovsd  (%r11,%rbx,8), %xmm3
    vmulsd  %xmm12, %xmm14, %xmm2     # s*acc
    vmulsd  %xmm3, %xmm15, %xmm3      # t*P
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Lrem_loop

.Lnext_col:
    addq    %r15, %r11                # advance to next P column
    addq    %rbp, %r12                # advance to next V column
    incq    %r10
    jmp     .Lcolumn_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   blend_product, .-blend_product

    .section .note.GNU-stack,"",@progbits

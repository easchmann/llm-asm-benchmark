    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack to 16 bytes

    # Save all pointer arguments in callee‑saved registers that survive calls
    movq    %rdi, %rbp              # ni
    movq    %rsi, %r12              # nj
    movq    %rdx, %r13              # nk
    movq    %rcx, %r14              # nl
    movq    %r8,  %r15              # nm

    # Load matrix pointers from the stack into the remaining callee‑saved regs
    movq    56(%rsp), %r8           # A
    movq    64(%rsp), %r9           # B
    movq    72(%rsp), %r10          # F
    movq    80(%rsp), %r11          # C
    movq    88(%rsp), %rbx          # D
    movq    96(%rsp), %rcx          # G

    # Save these pointers on our own stack frame (offset relative to current %rsp)
    movq    %r8, 0(%rsp)            # A
    movq    %r9, 8(%rsp)            # B
    movq    %r10, 16(%rsp)          # F
    movq    %r11, 24(%rsp)          # C
    movq    %rbx, 32(%rsp)          # D
    movq    %rcx, 40(%rsp)          # G

    # Use E pointer (original %r9) – it is still in %r9 at entry.
    # We'll move it to a callee‑saved reg now:
    movq    %r9, %rbx               # E

    # ------------------- Product 1: E = A * B -------------------
    movq    %rbp, %rdi              # p = ni
    movq    %r13, %rdx              # r = nk
    movq    %r12, %rcx              # q = nj
    movq    %rbx, %r8               # X = E
    movq    0(%rsp), %r9            # Y = A
    movq    8(%rsp), %rsi           # Z = B
    call    product

    # ------------------- Product 2: F = C * D -------------------
    movq    %r12, %rdi              # p = nj
    movq    %r15, %rdx              # r = nm
    movq    %r14, %rcx              # q = nl
    movq    16(%rsp), %r8           # X = F
    movq    24(%rsp), %r9           # Y = C
    movq    32(%rsp), %rsi          # Z = D
    call    product

    # ------------------- Product 3: G = E * F -------------------
    movq    %rbp, %rdi              # p = ni
    movq    %r12, %rdx              # r = nj
    movq    %r14, %rcx              # q = nl
    movq    40(%rsp), %r8           # X = G
    movq    %rbx, %r9               # Y = E
    movq    16(%rsp), %rsi          # Z = F
    call    product

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3

# ----------------------------------------------------------------
# Helper: product(rdi=p, rdx=r, rcx=q, r8=X, r9=Y, rsi=Z)
#     X = Y * Z   (p×q) = (p×r) * (r×q)
# Uses only callee‑saved registers (safe because caller pushed them).
# ----------------------------------------------------------------
    .type product, @function
product:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp              # p
    movq    %rdx, %r13              # r
    movq    %rcx, %r12              # q
    movq    %r8,  %rbx              # X
    movq    %r9,  %r14              # Y
    movq    %rsi, %r15              # Z

    xorl    %eax, %eax              # i = 0
.Li_loop_prod:
    cmpq    %rbp, %rax
    jge     .Ldone_i_prod

    # Zero row i of X
    imulq   %r12, %rax              # i * q
    leaq    (%rbx,%rax,8), %rdi     # row address in X
    xorl    %ecx, %ecx              # j = 0
.Lzero_row_prod:
    cmpq    %r12, %rcx
    jge     .Lzero_done_prod
    movq    $0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lzero_row_prod
.Lzero_done_prod:

    xorl    %r9d, %r9d              # k = 0
.Lk_loop_prod:
    cmpq    %r13, %r9
    jge     .Lk_done_prod

    # Broadcast Y[i][k]
    movq    %r14, %r10
    imulq   %r13, %rax              # i * r
    leaq    (%r10,%rax,8), %r10
    vbroadcastsd (%r10,%r9,8), %ymm0

    # Vector part: j = 0 .. q&~3
    xorl    %ecx, %ecx
    movq    %r12, %r10
    andq    $-4, %r10
.Lvec_prod:
    cmpq    %r10, %rcx
    jge     .Lvec_done_prod

    # Z[k][j] address
    movq    %r15, %r11
    movq    %r9, %rdx
    imulq   %r12, %rdx              # k*q
    leaq    (%r11,%rdx,8), %r11

    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec_prod
.Lvec_done_prod:

    # Scalar tail
.Lscalar_prod:
    cmpq    %r12, %rcx
    jge     .Lscalar_done_prod

    movq    %r15, %r11
    movq    %r9, %rdx
    imulq   %r12, %rdx
    leaq    (%r11,%rdx,8), %r11

    movsd   (%r11,%rcx,8), %xmm1
    vmovddup %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   (%rdi,%rcx,8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_prod
.Lscalar_done_prod:

    incq    %r9
    jmp     .Lk_loop_prod
.Lk_done_prod:

    incq    %rax
    jmp     .Li_loop_prod
.Ldone_i_prod:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size product, .-product

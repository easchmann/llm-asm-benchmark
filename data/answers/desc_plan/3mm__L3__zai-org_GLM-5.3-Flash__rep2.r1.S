# mm3: G = (A*B) * (C*D), with E = A*B and F = C*D as intermediates.
# GNU assembler, AT&T syntax, x86-64 SysV, AVX (no AVX-512, no FMA3).

    .text
    .globl mm3
    .p2align 4
mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp                  # scratch slots: [rsp]=blklimit, [rsp+8]=E base

    # Save integer args: rbx=ni r12=nj r13=nk r14=nl r15=nm; r9=E (6th arg, intact)
    mov    %rdi, %rbx                 # ni
    mov    %rsi, %r12                 # nj
    mov    %rdx, %r13                 # nk
    mov    %rcx, %r14                 # nl
    mov    %r8,  %r15                 # nm
    mov    %r9, 8(%rsp)               # save E base for Phase 3

    # Stack args (after push rbp): [rbp+16]=A [rbp+24]=B [rbp+32]=F
    #                              [rbp+40]=C [rbp+48]=D [rbp+56]=G

# =====================================================================
# Phase 1: E = A x B        (A: ni x nk, B: nk x nj -> E: ni x nj)
# =====================================================================
    mov    %r12, %r10                 # r10 = nj*8 (B row stride, E row stride)
    shl    $3, %r10
    mov    %r13, %r11                 # r11 = nk*8 (A row stride)
    shl    $3, %r11
    mov    %r12, %rsi
    andl   $-4, %esi
    shl    $3, %rsi
    mov    %rsi, (%rsp)               # blklimit1 = (nj & ~3)*8
    mov    16(%rbp), %rax             # rax = A row base
    mov    %rbx, %r8                  # row counter = ni
.Lp1row:
    xor    %esi, %esi                 # coff = 0
.Lp1vec:
    cmp    (%rsp), %rsi
    jae    .Lp1tail
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %rax, %rdi                 # walker over A[i][*]
    mov    24(%rbp), %rcx             # rcx = B + coff
    add    %rsi, %rcx
    mov    %r13, %rdx                 # inner count = nk
.Lp1vk:
    vbroadcastsd (%rdi), %ymm1      # A[i][k]
    vmovupd (%rcx), %ymm2           # B[k][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp1vk
    vmovupd %ymm0, (%r9,%rsi)       # E[i][j..j+3]
    add    $32, %rsi
    jmp    .Lp1vec
.Lp1tail:
    cmp    %r10, %rsi
    jae    .Lp1end
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %rax, %rdi
    mov    24(%rbp), %rcx
    add    %rsi, %rcx
    mov    %r13, %rdx
.Lp1sk:
    vmovsd (%rdi), %xmm1            # A[i][k]
    vmulsd (%rcx), %xmm1, %xmm1     # * B[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp1sk
    vmovsd %xmm0, (%r9,%rsi)        # E[i][j]
    add    $8, %rsi
    jmp    .Lp1tail
.Lp1end:
    add    %r10, %r9                 # next E row
    add    %r11, %rax                # next A row
    dec    %r8
    jne    .Lp1row

# =====================================================================
# Phase 2: F = C x D        (C: nj x nm, D: nm x nl -> F: nj x nl)
# rows = nj, inner = nm, wide = nl
# =====================================================================
    mov    %r14, %r10                 # r10 = nl*8 (D row stride, F row stride)
    shl    $3, %r10
    mov    %r15, %r11                 # r11 = nm*8 (C row stride)
    shl    $3, %r11
    mov    %r14, %rsi
    andl   $-4, %esi
    shl    $3, %rsi
    mov    %rsi, (%rsp)               # blklimit2 = (nl & ~3)*8
    mov    32(%rbp), %r9              # r9 = F
    mov    40(%rbp), %rax             # rax = C
    mov    %r12, %r8                  # row counter = nj
.Lp2row:
    xor    %esi, %esi
.Lp2vec:
    cmp    (%rsp), %rsi
    jae    .Lp2tail
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %rax, %rdi                 # walker over C[j][*]
    mov    48(%rbp), %rcx             # rcx = D + coff
    add    %rsi, %rcx
    mov    %r15, %rdx                 # inner count = nm
.Lp2vk:
    vbroadcastsd (%rdi), %ymm1      # C[j][m]
    vmovupd (%rcx), %ymm2           # D[m][l..l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp2vk
    vmovupd %ymm0, (%r9,%rsi)       # F[j][l..l+3]
    add    $32, %rsi
    jmp    .Lp2vec
.Lp2tail:
    cmp    %r10, %rsi
    jae    .Lp2end
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %rax, %rdi
    mov    48(%rbp), %rcx
    add    %rsi, %rcx
    mov    %r15, %rdx
.Lp2sk:
    vmovsd (%rdi), %xmm1            # C[j][m]
    vmulsd (%rcx), %xmm1, %xmm1     # * D[m][l]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp2sk
    vmovsd %xmm0, (%r9,%rsi)        # F[j][l]
    add    $8, %rsi
    jmp    .Lp2tail
.Lp2end:
    add    %r10, %r9                 # next F row
    add    %r11, %rax                # next C row
    dec    %r8
    jne    .Lp2row

# =====================================================================
# Phase 3: G = E x F        (E: ni x nj, F: nj x nl -> G: ni x nl)
# rows = ni, inner = nj, wide = nl (blklimit2 already in [rsp])
# =====================================================================
    mov    %r14, %r10                 # r10 = nl*8 (F row stride, G row stride)
    shl    $3, %r10
    mov    %r12, %r11                 # r11 = nj*8 (E row stride)
    shl    $3, %r11
    mov    56(%rbp), %r9              # r9 = G
    mov    8(%rsp), %rax              # rax = E base
    mov    %rbx, %r8                  # row counter = ni
.Lp3row:
    xor    %esi, %esi
.Lp3vec:
    cmp    (%rsp), %rsi
    jae    .Lp3tail
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %rax, %rdi                 # walker over E[i][*]
    mov    32(%rbp), %rcx             # rcx = F + coff
    add    %rsi, %rcx
    mov    %r12, %rdx                 # inner count = nj
.Lp3vk:
    vbroadcastsd (%rdi), %ymm1      # E[i][j]
    vmovupd (%rcx), %ymm2           # F[j][l..l+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp3vk
    vmovupd %ymm0, (%r9,%rsi)       # G[i][l..l+3]
    add    $32, %rsi
    jmp    .Lp3vec
.Lp3tail:
    cmp    %r10, %rsi
    jae    .Lp3end
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %rax, %rdi
    mov    32(%rbp), %rcx
    add    %rsi, %rcx
    mov    %r12, %rdx
.Lp3sk:
    vmovsd (%rdi), %xmm1            # E[i][j]
    vmulsd (%rcx), %xmm1, %xmm1     # * F[j][l]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    %r10, %rcx
    dec    %rdx
    jne    .Lp3sk
    vmovsd %xmm0, (%r9,%rsi)        # G[i][l]
    add    $8, %rsi
    jmp    .Lp3tail
.Lp3end:
    add    %r10, %r9                 # next G row
    add    %r11, %rax                # next E row
    dec    %r8
    jne    .Lp3row

    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

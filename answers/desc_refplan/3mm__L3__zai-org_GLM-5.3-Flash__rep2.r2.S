# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   E (ni x nj) = A (ni x nk) * B (nk x nj)
#   F (nj x nl) = C (nj x nm) * D (nm x nl)
#   G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# GNU assembler, AT&T syntax, System V ABI.

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

# Stack layout after prologue (offsets from %rsp):
#   0(%rsp)=ni   8(%rsp)=nj  16(%rsp)=nk  24(%rsp)=nl  32(%rsp)=nm
# The six stack arguments sit at 8,16,24,32,40,48 above rsp on entry; the
# six register pushes (48 bytes) plus this 40-byte frame shift them to:
#   96(%rsp)=A  104(%rsp)=B  112(%rsp)=F  120(%rsp)=C  128(%rsp)=D  136(%rsp)=G
#
# Each product X(p x q) = Y(p x r) * Z(r x q) uses:
#   r11 = rows remaining      r13 = current row of X    r14 = current row of Y
#   r12 = base of Z           r15 = current row of Z    rbx = &Y[i][k]
#   rbp = k counter (r..1)    rax = column index j      rcx = 0 (for zeroing)
#   rdx = 8*q (row stride of X and Z)   rsi = 8*r (row stride of Y)
#   r10 = q & ~3 (vector bound)   rdi = q & 3 (scalar tail count)
#   ymm0 = broadcast of Y[i][k]   ymm2 = data temporary
#
# Per row i of X: the row is zeroed (vector part, then scalar tail), then for
# k = 0..r-1 a broadcast of Y[i][k] (rbx advances by 8 per k) is multiplied
# against row k of Z and added into row i of X.
#
# Note: %rdi is clobbered by the zero-tail loop (decremented to zero), so it
# is recomputed from %rdx (= 8*q, hence q = %rdx >> 3) before the k loop so
# the accumulate scalar tail has the correct count for every k.

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, (%rsp)           # ni
    movq    %rsi, 8(%rsp)          # nj
    movq    %rdx, 16(%rsp)         # nk
    movq    %rcx, 24(%rsp)         # nl
    movq    %r8, 32(%rsp)          # nm
    # E stays in %r9: X of product 1, Y of product 3.

# ======================= Product 1: E = A * B =======================
    movq    8(%rsp), %r10          # q = nj
    movq    %r10, %rdi
    movq    8(%rsp), %rdx
    salq    $3, %rdx               # 8*nj : row stride of E and B
    andq    $-4, %r10              # vector part length
    andq    $3, %rdi               # scalar tail length
    movq    16(%rsp), %rsi         # r = nk
    salq    $3, %rsi               # 8*nk : row stride of A
    movq    (%rsp), %r11           # p = ni
    movq    %r9, %r13              # X = E
    movq    96(%rsp), %r14         # Y = A
    movq    104(%rsp), %r12        # Z = B
    xorl    %ecx, %ecx
.Lrowa:
    vpxor   %xmm0, %xmm0, %xmm0    # zero row i of E
    xorl    %eax, %eax
.Lzva:
    cmpq    %r10, %rax
    jae     .Lzta
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzva
.Lzta:
    testl   %edi, %edi
    jz      .Lzda
.Lzta2:
    movq    %rcx, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lzta2
.Lzda:
    movq    %rdx, %rdi             # restore tail count: (8*q)>>3 & 3 = q & 3
    shrq    $3, %rdi
    andq    $3, %rdi
    movq    %r12, %r15             # Z at row 0
    movq    %r14, %rbx             # &A[i][0]
    movq    16(%rsp), %rbp         # k count = nk
.Lka:
    vbroadcastsd (%rbx), %ymm0     # A[i][k]
    xorl    %eax, %eax
.Lva:
    cmpq    %r10, %rax
    jae     .Lvta
    vmovupd (%r15,%rax,8), %ymm2   # B[k][j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lva
.Lvta:
    testl   %edi, %edi
    jz      .Lvda
.Lvta2:
    vmovsd  (%r15,%rax,8), %xmm2   # B[k][j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lvta2
.Lvda:
    addq    %rdx, %r15             # next row of B
    addq    $8, %rbx               # next element A[i][k]
    decq    %rbp
    jnz     .Lka
    addq    %rdx, %r13             # next row of E
    addq    %rsi, %r14             # next row of A
    decq    %r11
    jnz     .Lrowa

# ======================= Product 2: F = C * D =======================
    movq    24(%rsp), %r10         # q = nl
    movq    %r10, %rdi
    movq    24(%rsp), %rdx
    salq    $3, %rdx               # 8*nl : row stride of F and D
    andq    $-4, %r10
    andq    $3, %rdi
    movq    32(%rsp), %rsi         # r = nm
    salq    $3, %rsi               # 8*nm : row stride of C
    movq    8(%rsp), %r11          # p = nj
    movq    112(%rsp), %r13        # X = F
    movq    120(%rsp), %r14        # Y = C
    movq    128(%rsp), %r12        # Z = D
    xorl    %ecx, %ecx
.Lrowb:
    vpxor   %xmm0, %xmm0, %xmm0    # zero row j of F
    xorl    %eax, %eax
.Lzvb:
    cmpq    %r10, %rax
    jae     .Lztb
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzvb
.Lztb:
    testl   %edi, %edi
    jz      .Lzdb
.Lztb2:
    movq    %rcx, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lztb2
.Lzdb:
    movq    %rdx, %rdi             # restore tail count
    shrq    $3, %rdi
    andq    $3, %rdi
    movq    %r12, %r15             # Z at row 0
    movq    %r14, %rbx             # &C[j][0]
    movq    32(%rsp), %rbp         # k count = nm
.Lkb:
    vbroadcastsd (%rbx), %ymm0     # C[j][m]
    xorl    %eax, %eax
.Lvb:
    cmpq    %r10, %rax
    jae     .Lvtb
    vmovupd (%r15,%rax,8), %ymm2   # D[m][l..l+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvb
.Lvtb:
    testl   %edi, %edi
    jz      .Lvdb
.Lvtb2:
    vmovsd  (%r15,%rax,8), %xmm2   # D[m][l]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lvtb2
.Lvdb:
    addq    %rdx, %r15             # next row of D
    addq    $8, %rbx               # next element C[j][m]
    decq    %rbp
    jnz     .Lkb
    addq    %rdx, %r13             # next row of F
    addq    %rsi, %r14             # next row of C
    decq    %r11
    jnz     .Lrowb

# ======================= Product 3: G = E * F =======================
    movq    24(%rsp), %r10         # q = nl
    movq    %r10, %rdi
    movq    24(%rsp), %rdx
    salq    $3, %rdx               # 8*nl : row stride of G and F
    andq    $-4, %r10
    andq    $3, %rdi
    movq    8(%rsp), %rsi          # r = nj
    salq    $3, %rsi               # 8*nj : row stride of E
    movq    (%rsp), %r11           # p = ni
    movq    136(%rsp), %r13        # X = G
    movq    %r9, %r14              # Y = E
    movq    112(%rsp), %r12        # Z = F
    xorl    %ecx, %ecx
.Lrowc:
    vpxor   %xmm0, %xmm0, %xmm0    # zero row i of G
    xorl    %eax, %eax
.Lzvc:
    cmpq    %r10, %rax
    jae     .Lztc
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzvc
.Lztc:
    testl   %edi, %edi
    jz      .Lzdc
.Lztc2:
    movq    %rcx, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lztc2
.Lzdc:
    movq    %rdx, %rdi             # restore tail count
    shrq    $3, %rdi
    andq    $3, %rdi
    movq    %r12, %r15             # Z at row 0
    movq    %r14, %rbx             # &E[i][0]
    movq    8(%rsp), %rbp          # k count = nj
.Lkc:
    vbroadcastsd (%rbx), %ymm0     # E[i][k]
    xorl    %eax, %eax
.Lvc:
    cmpq    %r10, %rax
    jae     .Lvtc
    vmovupd (%r15,%rax,8), %ymm2   # F[k][l..l+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvc
.Lvtc:
    testl   %edi, %edi
    jz      .Lvdc
.Lvtc2:
    vmovsd  (%r15,%rax,8), %xmm2   # F[k][l]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    decq    %rdi
    jnz     .Lvtc2
.Lvdc:
    addq    %rdx, %r15             # next row of F
    addq    $8, %rbx               # next element E[i][k]
    decq    %rbp
    jnz     .Lkc
    addq    %rdx, %r13             # next row of G
    addq    %rsi, %r14             # next row of E
    decq    %r11
    jnz     .Lrowc

    addq    $40, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits

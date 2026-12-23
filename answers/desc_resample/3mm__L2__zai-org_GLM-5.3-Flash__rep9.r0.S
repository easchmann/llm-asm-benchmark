# mm3.S — G = (A·B)·(C·D)
# GNU assembler, AT&T syntax, x86-64 System V, Linux.
# Uses AVX (no AVX-512, no FMA). E and F are used as scratch space.

    .text
    .globl mm3
    .type  mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Integer args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args:   8(%rsp)=A  16(%rsp)=B  24(%rsp)=F  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $104, %rsp               # keeps rsp 16-byte aligned before calls

    # ---- spill integer args into the frame ----
    mov    %rdi, 0(%rsp)            # ni
    mov    %rsi, 8(%rsp)            # nj
    mov    %rdx, 16(%rsp)           # nk
    mov    %rcx, 24(%rsp)           # nl
    mov    %r8,  32(%rsp)           # nm
    mov    %r9,  40(%rsp)           # E

    # entry rsp = frame rsp + 152 (104 frame + 48 pushed regs + 8 ret addr)
    mov    160(%rsp), %rax
    mov    %rax, 48(%rsp)           # A
    mov    168(%rsp), %rax
    mov    %rax, 56(%rsp)           # B
    mov    176(%rsp), %rax
    mov    %rax, 64(%rsp)           # F
    mov    184(%rsp), %rax
    mov    %rax, 72(%rsp)           # C
    mov    192(%rsp), %rax
    mov    %rax, 80(%rsp)           # D
    mov    200(%rsp), %rax
    mov    %rax, 88(%rsp)           # G

    # ---------------- E(ni x nj) = A(ni x nk) * B(nk x nj) ----------------
    mov    0(%rsp),  %rdi           # m = ni
    mov    8(%rsp),  %rsi           # n = nj
    mov    16(%rsp), %rdx           # k = nk
    mov    48(%rsp), %rcx           # A
    mov    16(%rsp), %r8            # lda = nk
    mov    56(%rsp), %r9            # B
    mov    8(%rsp),  %r10           # ldb = nj
    mov    40(%rsp), %r11           # C = E
    mov    8(%rsp),  %rax           # ldc = nj
    call   .Lmatmul

    # ---------------- F(nj x nl) = C(nj x nm) * D(nm x nl) ----------------
    mov    8(%rsp),  %rdi           # m = nj
    mov    24(%rsp), %rsi           # n = nl
    mov    32(%rsp), %rdx           # k = nm
    mov    72(%rsp), %rcx           # A = C
    mov    32(%rsp), %r8            # lda = nm
    mov    80(%rsp), %r9            # B = D
    mov    24(%rsp), %r10           # ldb = nl
    mov    64(%rsp), %r11           # C = F
    mov    24(%rsp), %rax           # ldc = nl
    call   .Lmatmul

    # ---------------- G(ni x nl) = E(ni x nj) * F(nj x nl) ----------------
    mov    0(%rsp),  %rdi           # m = ni
    mov    24(%rsp), %rsi           # n = nl
    mov    8(%rsp),  %rdx           # k = nj
    mov    40(%rsp), %rcx           # A = E
    mov    8(%rsp),  %r8            # lda = nj
    mov    64(%rsp), %r9            # B = F
    mov    24(%rsp), %r10           # ldb = nl
    mov    88(%rsp), %r11           # C = G
    mov    24(%rsp), %rax           # ldc = nl
    call   .Lmatmul

    add    $104, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    vzeroupper
    ret

# ---------------------------------------------------------------------------
# Internal kernel: C(m x n) = A(m x k) * B(k x n), row-major with strides.
# Internal calling convention (exported function mm3 preserves the standard
# callee-saved registers itself, so this kernel may freely clobber everything):
#     rdi = m   rsi = n   rdx = k
#     rcx = A   r8  = lda  r9  = B   r10 = ldb   r11 = C   rax = ldc
# Algorithm: for each row i, zero C row, then for each p accumulate
# a = A[i][p] * B[p][:] into C[i][:], vectorized 4 doubles per iteration.
# ---------------------------------------------------------------------------
.Lmatmul:
    mov    %rdi, %r15               # i counter = m
    mov    %rdx, %rdi               # rdi = k (constant)
    mov    %r8,  %rbx
    shl    $3,   %rbx               # lda * 8 (A row stride, bytes)
    mov    %r10, %r12
    shl    $3,   %r12               # ldb * 8 (B row stride, bytes)
    mov    %rax, %r14
    shl    $3,   %r14               # ldc * 8 (C row stride, bytes)
    mov    %r9,  %rbp               # B base
    mov    %r11, %r13               # C base
    mov    %rcx, %r9                # current A row pointer
    mov    %r13, %r10               # current C row pointer

.Li_loop:
    # ---- zero the C row (n doubles) ----
    vxorpd %ymm3, %ymm3, %ymm3
    xor    %eax, %eax
    mov    %rsi, %rcx
.Lzero_vec:
    cmp    $4, %rcx
    jb     .Lzero_tail
    vmovupd %ymm3, (%r10,%rax)
    add    $32, %rax
    sub    $4, %rcx
    jnz    .Lzero_vec
    jmp    .Lp_init
.Lzero_tail:
    movq   $0, (%r10,%rax)
    add    $8, %rax
    dec    %rcx
    jnz    .Lzero_tail

.Lp_init:
    mov    %rdi, %r11               # p counter = k
    mov    %rbp, %r8                # current B row pointer
    mov    %r9,  %rdx               # current A element pointer

.Lp_loop:
    vbroadcastsd (%rdx), %ymm0    # ymm0 = a (all 4 lanes)
    xor    %eax, %eax
    mov    %rsi, %rcx               # j counter = n
.Lj_vec:
    cmp    $4, %rcx
    jb     .Lj_tail
    vmovupd (%r8,%rax), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1    # a * B[p][j..j+3]
    vaddpd (%r10,%rax), %ymm1, %ymm2
    vmovupd %ymm2, (%r10,%rax)
    add    $32, %rax
    sub    $4, %rcx
    jnz    .Lj_vec
    jmp    .Lp_next
.Lj_tail:
    vmovsd (%r8,%rax), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r10,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rax)
    add    $8, %rax
    dec    %rcx
    jnz    .Lj_tail

.Lp_next:
    add    $8, %rdx                 # next element of A row
    add    %r12, %r8                # next B row
    dec    %r11
    jnz    .Lp_loop

    add    %rbx, %r9                # next A row
    add    %r14, %r10               # next C row
    dec    %r15
    jnz    .Li_loop
    ret

    .size mm3, .-mm3

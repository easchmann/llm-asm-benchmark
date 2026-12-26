    .text
    .globl mm3
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   E = A * B    (ni x nk) * (nk x nj)
#   F = C * D    (nj x nm) * (nm x nl)
#   G = E * F    (ni x nj) * (nj x nl)
#
# Uses AVX2 (broadcast) and AVX.
# No external calls.

.macro MMULT
    # On entry:
    #   r12 = M (rows of A, rows of C)
    #   r13 = N (cols of B, cols of C)
    #   r14 = K (cols of A, rows of B)
    #   r15 = A
    #   rbx = B
    #   r9  = C
    # Clobbers: rax, rcx, rdx, rsi, rdi, r8, r10, r11, ymm0-ymm4

    xorq %r10, %r10                 # i = 0
.Louter_i\@:
    cmpq %r12, %r10
    jge .Louter_end\@

    # r11 = &C[i][0]
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %r11

    # Zero row i of C
    xorl %ecx, %ecx                 # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_vector\@:
    leaq 4(%rcx), %rax              # rcx+4
    cmpq %r13, %rax
    jg .Lzero_scalar\@
    vmovupd %ymm0, (%r11,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_vector\@
.Lzero_scalar\@:
    cmpq %r13, %rcx
    jge .Lzero_done\@
.Lzero_scalar_loop\@:
    movq $0, (%r11,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lzero_scalar_loop\@
.Lzero_done\@:

    # k loop
    xorl %r8d, %r8d                 # k = 0
.Lk_loop\@:
    cmpq %r14, %r8
    jge .Lk_done\@

    # a = A[i*K + k], broadcast to ymm1
    movq %r10, %rax
    imulq %r14, %rax
    addq %r8, %rax
    leaq (%r15,%rax,8), %rdi
    vbroadcastsd (%rdi), %ymm1

    # rdx = &B[k][0]
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rdx

    # j loop, vector part (4 doubles)
    xorl %ecx, %ecx                 # j = 0
.Lk_j_vector\@:
    leaq 4(%rcx), %rax
    cmpq %r13, %rax
    jg .Lk_j_scalar\@
    vmovupd (%rdx,%rcx,8), %ymm2    # b = B[k][j..j+3]
    vmovupd (%r11,%rcx,8), %ymm3    # c = C[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rcx,8)
    addq $4, %rcx
    jmp .Lk_j_vector\@
.Lk_j_scalar\@:
    cmpq %r13, %rcx
    jge .Lk_j_done\@
.Lk_j_scalar_loop\@:
    vmovsd (%rdx,%rcx,8), %xmm2
    vmovsd (%r11,%rcx,8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lk_j_scalar_loop\@
.Lk_j_done\@:

    incq %r8
    jmp .Lk_loop\@
.Lk_done\@:

    incq %r10
    jmp .Louter_i\@
.Louter_end\@:
.endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments to local stack
    movq %rdi, -8(%rbp)     # ni
    movq %rsi, -16(%rbp)    # nj
    movq %rdx, -24(%rbp)    # nk
    movq %rcx, -32(%rbp)    # nl
    movq %r8,  -40(%rbp)    # nm
    movq %r9,  -48(%rbp)    # E

    # ---------- E = A * B ----------
    movq -8(%rbp), %r12     # M = ni
    movq -16(%rbp), %r13    # N = nj
    movq -24(%rbp), %r14    # K = nk
    movq 16(%rbp), %r15     # A
    movq 24(%rbp), %rbx     # B
    movq -48(%rbp), %r9     # C = E
    MMULT

    # ---------- F = C * D ----------
    movq -16(%rbp), %r12    # M = nj
    movq -32(%rbp), %r13    # N = nl
    movq -40(%rbp), %r14    # K = nm
    movq 40(%rbp), %r15     # C
    movq 48(%rbp), %rbx     # D
    movq 32(%rbp), %r9      # C = F
    MMULT

    # ---------- G = E * F ----------
    movq -8(%rbp), %r12     # M = ni
    movq -32(%rbp), %r13    # N = nl
    movq -16(%rbp), %r14    # K = nj
    movq -48(%rbp), %r15    # E
    movq 32(%rbp), %rbx     # F
    movq 56(%rbp), %r9      # C = G
    MMULT

    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

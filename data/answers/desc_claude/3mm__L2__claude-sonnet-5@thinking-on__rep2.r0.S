    .text
    .globl mm3
    .type mm3,@function

    # Generic matmul macro: computes
    #   OUT[i*N+j] = sum_{k=0}^{K-1} A[i*K+k] * B[k*N+j]
    # for i in [0,M), j in [0,N)
    # M_OFF,K_OFF,N_OFF,A_OFF,B_OFF,C_OFF are byte offsets into (%rsp)
    # holding the dimension values / pointers. SUF makes labels unique.
    .macro MATMUL M_OFF, K_OFF, N_OFF, A_OFF, B_OFF, C_OFF, SUF
    movq $0, 96(%rsp)
.Lloop_i\SUF:
    movq 96(%rsp), %rax
    cmpq \M_OFF(%rsp), %rax
    jge .Ldone_i\SUF

    movq $0, 104(%rsp)
.Lloop_j\SUF:
    movq 104(%rsp), %rax
    cmpq \N_OFF(%rsp), %rax
    jge .Ldone_j\SUF

    xorpd %xmm0, %xmm0
    movq $0, 112(%rsp)
.Lloop_k\SUF:
    movq 112(%rsp), %rax
    cmpq \K_OFF(%rsp), %rax
    jge .Ldone_k\SUF

    # xmm1 = A[i*K+k]
    movq 96(%rsp), %rax
    movq \K_OFF(%rsp), %rcx
    imulq %rcx, %rax
    addq 112(%rsp), %rax
    movq \A_OFF(%rsp), %rdx
    movsd (%rdx,%rax,8), %xmm1

    # xmm2 = B[k*N+j]
    movq 112(%rsp), %rax
    movq \N_OFF(%rsp), %rcx
    imulq %rcx, %rax
    addq 104(%rsp), %rax
    movq \B_OFF(%rsp), %rdx
    movsd (%rdx,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movq 112(%rsp), %rax
    incq %rax
    movq %rax, 112(%rsp)
    jmp .Lloop_k\SUF
.Ldone_k\SUF:
    # OUT[i*N+j] = sum
    movq 96(%rsp), %rax
    movq \N_OFF(%rsp), %rcx
    imulq %rcx, %rax
    addq 104(%rsp), %rax
    movq \C_OFF(%rsp), %rdx
    movsd %xmm0, (%rdx,%rax,8)

    movq 104(%rsp), %rax
    incq %rax
    movq %rax, 104(%rsp)
    jmp .Lloop_j\SUF
.Ldone_j\SUF:
    movq 96(%rsp), %rax
    incq %rax
    movq %rax, 96(%rsp)
    jmp .Lloop_i\SUF
.Ldone_i\SUF:
    .endm

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Incoming registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Incoming stack (relative to entry rsp, before any push/sub):
#   [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
#
# Local frame layout (relative to our rsp after "sub rsp,128"):
#   0: ni   8: nj   16: nk  24: nl  32: nm  40: E
#   48: A   56: B   64: F   72: C   80: D   88: G
#   96: i  104: j  112: k

mm3:
    sub $128, %rsp

    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8,  32(%rsp)     # nm
    movq %r9,  40(%rsp)     # E

    movq 136(%rsp), %rax    # A  (orig [rsp_old+8])
    movq %rax, 48(%rsp)
    movq 144(%rsp), %rax    # B  (orig [rsp_old+16])
    movq %rax, 56(%rsp)
    movq 152(%rsp), %rax    # F  (orig [rsp_old+24])
    movq %rax, 64(%rsp)
    movq 160(%rsp), %rax    # C  (orig [rsp_old+32])
    movq %rax, 72(%rsp)
    movq 168(%rsp), %rax    # D  (orig [rsp_old+40])
    movq %rax, 80(%rsp)
    movq 176(%rsp), %rax    # G  (orig [rsp_old+48])
    movq %rax, 88(%rsp)

    # E = A * B   (M=ni, K=nk, N=nj)
    MATMUL 0, 16, 8, 48, 56, 40, _1

    # F = C * D   (M=nj, K=nm, N=nl)
    MATMUL 8, 32, 24, 72, 80, 64, _2

    # G = E * F   (M=ni, K=nj, N=nl)
    MATMUL 0, 8, 24, 40, 64, 88, _3

    add $128, %rsp
    ret

    .size mm3, .-mm3

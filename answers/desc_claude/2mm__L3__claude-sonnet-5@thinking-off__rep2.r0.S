# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 args on entry:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A
#   stack (relative to rsp at entry): [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
#
# Step1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]          (ni x nj)
# Step2: D[i][l]   = beta*D[i][l] + sum_j tmp[i][j]*C[j][l] (ni x nl)

.globl mm2
.text
.p2align 4
mm2:
    pushq   %rbx          # +8
    pushq   %r12          # +16
    pushq   %r13          # +24
    pushq   %r14          # +32
    pushq   %r15          # +40
    pushq   %rbp          # +48
    # 6 pushes done = 48 bytes. Original stack args now at [rsp+48+8/16/24].

    movq    %rdi, %r10    # ni
    movq    %rsi, %r11    # nj
    movq    %rdx, %r12    # nk
    movq    %rcx, %r13    # nl
    movq    %r8,  %r14    # tmp
    movq    %r9,  %rbx    # A

    movq    48+8(%rsp), %r15    # B
    movq    48+16(%rsp), %rbp   # C
    movq    48+24(%rsp), %rax   # D
    pushq   %rax                # save D; now 7 pushes = 56 bytes total

    movsd   %xmm0, %xmm8        # alpha preserved
    movsd   %xmm1, %xmm9        # beta preserved

    # ---------------- Step 1: tmp = alpha * (A * B) ----------------
    xorq    %rax, %rax          # i = 0
s1_i_loop:
    cmpq    %r10, %rax
    jge     s1_i_end

    movq    %rax, %rdx
    imulq   %r11, %rdx          # i*nj
    leaq    (%r14,%rdx,8), %rsi # rsi = &tmp[i][0]

    xorq    %rcx, %rcx
    xorpd   %xmm2, %xmm2
s1_zero_loop:
    cmpq    %r11, %rcx
    jge     s1_zero_end
    movsd   %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     s1_zero_loop
s1_zero_end:

    movq    %rax, %rdx
    imulq   %r12, %rdx          # i*nk
    leaq    (%rbx,%rdx,8), %rdi # rdi = &A[i][0]

    xorq    %r8, %r8            # k = 0
    movq    %r15, %r9           # r9 = &B[k][0], starts at B[0][0]
s1_k_loop:
    cmpq    %r12, %r8
    jge     s1_k_end

    movsd   (%rdi,%r8,8), %xmm3 # a = A[i][k]

    xorq    %rcx, %rcx          # j = 0
s1_j_loop:
    cmpq    %r11, %rcx
    jge     s1_j_end
    movsd   (%r9,%rcx,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%rsi,%rcx,8), %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     s1_j_loop
s1_j_end:

    leaq    (%r9,%r11,8), %r9   # advance B pointer by one row (nj elements)
    incq    %r8
    jmp     s1_k_loop
s1_k_end:

    xorq    %rcx, %rcx
s1_scale_loop:
    cmpq    %r11, %rcx
    jge     s1_scale_end
    movsd   (%rsi,%rcx,8), %xmm4
    mulsd   %xmm8, %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     s1_scale_loop
s1_scale_end:

    incq    %rax
    jmp     s1_i_loop
s1_i_end:

    # ---------------- Step 2: D = beta*D + tmp * C ----------------
    popq    %r9                 # D pointer (restore from saved slot)

    xorq    %rax, %rax          # i = 0
s2_i_loop:
    cmpq    %r10, %rax
    jge     s2_i_end

    movq    %rax, %rdx
    imulq   %r13, %rdx          # i*nl
    leaq    (%r9,%rdx,8), %rsi  # rsi = &D[i][0]

    xorq    %rcx, %rcx
s2_beta_loop:
    cmpq    %r13, %rcx
    jge     s2_beta_end
    movsd   (%rsi,%rcx,8), %xmm4
    mulsd   %xmm9, %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     s2_beta_loop
s2_beta_end:

    movq    %rax, %rdx
    imulq   %r11, %rdx          # i*nj
    leaq    (%r14,%rdx,8), %rdi # rdi = &tmp[i][0]

    xorq    %r8, %r8            # j = 0
s2_j_loop:
    cmpq    %r11, %r8
    jge     s2_j_end

    movsd   (%rdi,%r8,8), %xmm3 # t = tmp[i][j]

    movq    %r8, %rdx
    imulq   %r13, %rdx          # j*nl
    leaq    (%rbp,%rdx,8), %r12 # r12 = &C[j][0]  (nk no longer needed after step1)

    xorq    %rcx, %rcx          # l = 0
s2_l_loop:
    cmpq    %r13, %rcx
    jge     s2_l_end
    movsd   (%r12,%rcx,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%rsi,%rcx,8), %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     s2_l_loop
s2_l_end:

    incq    %r8
    jmp     s2_j_loop
s2_j_end:

    incq    %rax
    jmp     s2_i_loop
s2_i_end:

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

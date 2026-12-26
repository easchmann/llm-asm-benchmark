# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp = alpha * A(ni x nk) * B(nk x nj)
# D   = beta*D + tmp * C(nj x nl)
#
# GNU assembler, AT&T syntax, System V AMD64.
# Integer args: rdi=ni rsi=nj rdx=nk rcx=nl
# Double args:  xmm0=alpha xmm1=beta
# Pointer args: r8=tmp r9=A, then on the stack: B, C, D

    .text
    .globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    subq  $40, %rsp                    # scratch for alpha/beta broadcasts

    # stack layout (relative to current %rsp):
    #   B at 80(%rsp), C at 88(%rsp), D at 96(%rsp)
    movq  %rdi, %rbx                   # rbx = ni
    movq  %rsi, %rbp                   # rbp = nj
    movq  %rdx, %r12                   # r12 = nk
    movq  %rcx, %r13                   # r13 = nl

    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm7         # ymm7 = alpha
    vmovsd %xmm1, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm6        # ymm6 = beta

    movq 80(%rsp), %rcx                # rcx = B base
    movq %rcx, %r11                    # r11 = B row cursor (monotonic)
    movq %r9,  %rdx                    # rdx = A row cursor
    movq %r8,  %rsi                    # rsi = tmp row cursor
    movq %rbp, %r15
    shlq $3, %r15                      # r15 = nj*8

# ================== phase 1: tmp = alpha * A * B ==================
    xorl %edi, %edi                    # i = 0
.Lp1_i:
    cmpq %rbx, %rdi
    jge .Lp1_done

    # zero tmp row [rsi, rsi + nj*8)
    xorl %eax, %eax
    movq %r15, %r10
    andq $-32, %r10
.Lp1_z4:
    cmpq %r10, %rax
    jge .Lp1_zt
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax)
    addq $32, %rax
    jmp .Lp1_z4
.Lp1_zt:
    cmpq %r15, %rax
    jge .Lp1_zdone
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rax)
    addq $8, %rax
    jmp .Lp1_zt
.Lp1_zdone:

    # for k: tmp_row[j] += (alpha*A[i,k]) * B[k,j]
    xorl %r9d, %r9d                    # k = 0
.Lp1_k:
    cmpq %r12, %r9
    jge .Lp1_rowend
    vbroadcastsd (%rdx,%r9,8), %ymm1   # A[i,k]
    vmulpd  %ymm7, %ymm1, %ymm1        # alpha * A[i,k]
    xorl %eax, %eax
    movq %r15, %r10
    andq $-32, %r10
.Lp1_j4:
    cmpq %r10, %rax
    jge .Lp1_jt
    vmovupd (%rsi,%rax), %ymm2         # tmp chunk
    vmovupd (%r11,%rax), %ymm3         # B[k, j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    addq $32, %rax
    jmp .Lp1_j4
.Lp1_jt:
    cmpq %r15, %rax
    jge .Lp1_knext
    movq %r15, %rcx
    subq %rax, %rcx
    cmpq $16, %rcx
    jl .Lp1_j1
    vmovupd (%r11,%rax), %xmm3
    vmovupd (%rsi,%rax), %xmm2
    vmulpd  %xmm1, %xmm3, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovupd %xmm2, (%rsi,%rax)
    addq $16, %rax
    jmp .Lp1_jt
.Lp1_j1:
    vmovsd (%r11,%rax), %xmm3
    vmovsd (%rsi,%rax), %xmm2
    vmulsd %xmm1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax)
.Lp1_knext:
    incq %r9
    addq %r15, %r11                    # next B row
    jmp .Lp1_k
.Lp1_rowend:
    leaq (%rsi,%rbp,8), %rsi           # next tmp row
    leaq (%rdx,%r12,8), %rdx           # next A row
    incq %rdi
    jmp .Lp1_i
.Lp1_done:

# ================== phase 2: D = beta*D + tmp * C ==================
    movq %r13, %r15
    shlq $3, %r15                      # r15 = nl*8
    movq 88(%rsp), %rcx                # rcx = C base
    movq 96(%rsp), %r14                # r14 = D row cursor
    movq %r8,  %rsi                    # rsi = tmp row cursor
    xorl %edi, %edi                    # i = 0
.Lp2_i:
    cmpq %rbx, %rdi
    jge .Lp2_done

    # D row *= beta
    xorl %eax, %eax
    movq %r15, %r10
    andq $-32, %r10
.Lp2_b4:
    cmpq %r10, %rax
    jge .Lp2_bt
    vmovupd (%r14,%rax), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax)
    addq $32, %rax
    jmp .Lp2_b4
.Lp2_bt:
    cmpq %r15, %rax
    jge .Lp2_bdone
    movq %r15, %rdx
    subq %rax, %rdx
    cmpq $16, %rdx
    jl .Lp2_b1
    vmovupd (%r14,%rax), %xmm2
    vmulpd  %xmm6, %xmm2, %xmm2
    vmovupd %xmm2, (%r14,%rax)
    addq $16, %rax
    jmp .Lp2_bt
.Lp2_b1:
    vmovsd (%r14,%rax), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%rax)
    addq $8, %rax
    jmp .Lp2_bt
.Lp2_bdone:

    # for k: D_row[j] += tmp[i,k] * C[k,j]
    xorl %r9d, %r9d                    # k = 0
    movq %rcx, %r11                    # C row cursor (reset per row)
.Lp2_k:
    cmpq %rbp, %r9
    jge .Lp2_rowend
    vbroadcastsd (%rsi,%r9,8), %ymm1   # tmp[i,k]
    xorl %eax, %eax
    movq %r15, %r10
    andq $-32, %r10
.Lp2_j4:
    cmpq %r10, %rax
    jge .Lp2_jt
    vmovupd (%r14,%rax), %ymm2         # D chunk
    vmovupd (%r11,%rax), %ymm3         # C[k, j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax)
    addq $32, %rax
    jmp .Lp2_j4
.Lp2_jt:
    cmpq %r15, %rax
    jge .Lp2_knext
    movq %r15, %r10
    subq %rax, %r10
    cmpq $16, %r10
    jl .Lp2_j1
    vmovupd (%r11,%rax), %xmm3
    vmovupd (%r14,%rax), %xmm2
    vmulpd  %xmm1, %xmm3, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovupd %xmm2, (%r14,%rax)
    addq $16, %rax
    jmp .Lp2_jt
.Lp2_j1:
    vmovsd (%r11,%rax), %xmm3
    vmovsd (%r14,%rax), %xmm2
    vmulsd %xmm1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%rax)
.Lp2_knext:
    incq %r9
    addq %r15, %r11                    # next C row
    jmp .Lp2_k
.Lp2_rowend:
    leaq (%rsi,%rbp,8), %rsi           # next tmp row
    addq %r15, %r14                    # next D row
    incq %rdi
    jmp .Lp2_i
.Lp2_done:

    vzeroupper
    addq $40, %rsp
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

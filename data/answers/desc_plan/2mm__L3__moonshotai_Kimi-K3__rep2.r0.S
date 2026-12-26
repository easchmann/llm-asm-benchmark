# mm2:  tmp = alpha * A*B ; D = beta*D + tmp*C
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A    [rsp+8]=B  [rsp+16]=C  [rsp+24]=D (at entry)
#
# After prologue (push rbp; mov rsp,rbp; 5 more pushes):
#   [rbp+16]=B  [rbp+24]=C  [rbp+32]=D   (rbp never moves again)
#
# Register plan:
#   rbx=ni  r12=nj  r13=nk  r14=nl  r15=tmp
#   phase 1: r9=A,  r10=B
#   phase 2: r9=D,  r10=C
#   rdi = i,  rsi = k (phase 1) / j (phase 2),  rdx = j/l (inner index)
#   r11 = inner trip count rounded down to multiple of 4
#   rax = current operand row pointer (B row / C row), also imul scratch
#   rcx = current output row pointer (tmp row / D row)
#   r8  = current secondary row pointer (A row / tmp row)
#   ymm14 = alpha x4, ymm15 = beta x4
#   ymm0 = broadcast coefficient, ymm1 = operand*coef, ymm2 = accumulator

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # rbx = ni
    movq    %rsi, %r12              # r12 = nj
    movq    %rdx, %r13              # r13 = nk
    movq    %rcx, %r14              # r14 = nl
    movq    %r8,  %r15              # r15 = tmp
    movq    16(%rbp), %r10          # r10 = B
                                    # r9  = A (already in place)

    # ymm14 = [alpha,alpha,alpha,alpha]   (AVX only)
    vunpcklpd %xmm0, %xmm0, %xmm14
    vinsertf128 $1, %xmm14, %ymm14, %ymm14
    # ymm15 = [beta,beta,beta,beta]
    vunpcklpd %xmm1, %xmm1, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15

    # ================= phase 1: tmp = alpha*A*B =================
    movq    %r12, %r11
    andq    $-4, %r11               # r11 = nj & -4  (vector bound)

    xorq    %rdi, %rdi              # i = 0
.Lp1_i:
    cmpq    %rbx, %rdi
    jge     .Lp1_done

    # r8 = A row i = A + i*nk
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %r8

    # rcx = tmp row i = tmp + i*nj
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r15,%rax,8), %rcx

    # ---- k = 0 initialization pass: tmp[i][*] = (alpha*A[i][0]) * B[0][*]
    vbroadcastsd (%r8), %ymm0       # A[i][0] in all lanes
    vmulpd  %ymm14, %ymm0, %ymm0    # alpha*A[i][0] in all lanes (and xmm0 low)

    xorq    %rdx, %rdx              # j = 0
.Lp1_i0v:
    cmpq    %r11, %rdx
    jge     .Lp1_i0t
    vmovupd (%r10,%rdx,8), %ymm1    # B row 0 (k=0 has zero row offset)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp1_i0v
.Lp1_i0t:
    cmpq    %r12, %rdx
    jge     .Lp1_i0done
    vmovsd  (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .Lp1_i0t
.Lp1_i0done:

    # ---- k = 1 .. nk-1: tmp[i][*] += (alpha*A[i][k]) * B[k][*]
    movq    $1, %rsi                # k = 1
.Lp1_k:
    cmpq    %r13, %rsi
    jge     .Lp1_kdone

    # rax = B row k = B + k*nj
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r10,%rax,8), %rax

    vbroadcastsd (%r8,%rsi,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0    # alpha*A[i][k]

    xorq    %rdx, %rdx              # j = 0
.Lp1_kv:
    cmpq    %r11, %rdx
    jge     .Lp1_kt
    vmovupd (%rax,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rcx,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp1_kv
.Lp1_kt:
    cmpq    %r12, %rdx
    jge     .Lp1_knext
    vmovsd  (%rax,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rcx,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .Lp1_kt
.Lp1_knext:
    incq    %rsi
    jmp     .Lp1_k
.Lp1_kdone:
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    # ============== phase 2: D = beta*D + tmp*C ==============
    movq    24(%rbp), %r10          # r10 = C
    movq    32(%rbp), %r9           # r9  = D

    movq    %r14, %r11
    andq    $-4, %r11               # r11 = nl & -4  (vector bound)

    xorq    %rdi, %rdi              # i = 0
.Lp2_i:
    cmpq    %rbx, %rdi
    jge     .Ldone

    # rcx = D row i = D + i*nl
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %rcx

    # r8 = tmp row i = tmp + i*nj
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r15,%rax,8), %r8

    # ---- beta pass: D[i][*] *= beta
    xorq    %rdx, %rdx              # l = 0
.Lp2_bv:
    cmpq    %r11, %rdx
    jge     .Lp2_bt
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp2_bv
.Lp2_bt:
    cmpq    %r14, %rdx
    jge     .Lp2_bdone
    vmovsd  (%rcx,%rdx,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .Lp2_bt
.Lp2_bdone:

    # ---- j = 0 .. nj-1: D[i][*] += tmp[i][j] * C[j][*]
    xorq    %rsi, %rsi              # j = 0
.Lp2_j:
    cmpq    %r12, %rsi
    jge     .Lp2_jdone

    # rax = C row j = C + j*nl
    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%r10,%rax,8), %rax

    vbroadcastsd (%r8,%rsi,8), %ymm0    # tmp[i][j] in all lanes

    xorq    %rdx, %rdx              # l = 0
.Lp2_jv:
    cmpq    %r11, %rdx
    jge     .Lp2_jt
    vmovupd (%rax,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rcx,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .Lp2_jv
.Lp2_jt:
    cmpq    %r14, %rdx
    jge     .Lp2_jnext
    vmovsd  (%rax,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rcx,%rdx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .Lp2_jt
.Lp2_jnext:
    incq    %rsi
    jmp     .Lp2_j
.Lp2_jdone:
    incq    %rdi
    jmp     .Lp2_i

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits

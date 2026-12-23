# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# Phase 2: D[i][j]  = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Integer args: ni=rdi nj=rsi nk=rdx nl=rcx ; doubles: alpha=xmm0 beta=xmm1
# Pointer args: tmp=r8 A=r9 B=8(%rsp) C=16(%rsp) D=24(%rsp) at entry.

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    # Save things that live in call-clobbered registers.
    movq    %rcx, (%rsp)            # nl
    vmovapd %xmm0, %xmm4            # alpha (kept in xmm4)
    vmovapd %xmm1, %xmm5            # beta  (kept in xmm5)

    movq    %rdi, %rbp              # ni
    movq    %rsi, %r12              # nj
    movq    %rdx, %r13              # nk
    movq    %r8,  %r14              # tmp base
    movq    88(%rsp), %rbx          # B base   (ret+8+48+32)
                                    # A base already in %r9

    # ---------------- Phase 1: tmp = alpha * (A * B) ----------------
    xorl    %r10d, %r10d            # i = 0
.L1row:
    # %rsi = &A[i][0] = A + i*nk
    movq    %r10, %rsi
    imulq   %r13, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi

    # %rdi = &tmp[i][0] = tmp + i*nj
    movq    %r10, %rdi
    imulq   %r12, %rdi
    shlq    $3, %rdi
    addq    %r14, %rdi

    # Zero tmp row i (vector part then scalar tail).
    movq    %r12, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx                # byte count for vector part
    xorl    %edx, %edx
    vxorpd  %ymm7, %ymm7, %ymm7
.Lzvec:
    cmpq    %rcx, %rdx
    jae     .Lztail
    vmovupd %ymm7, (%rdi,%rdx)
    addq    $32, %rdx
    jmp     .Lzvec
.Lztail:
    shrq    $3, %rdx                # back to element index j
    vxorpd  %xmm7, %xmm7, %xmm7
.Lzsca:
    cmpq    %r12, %rdx
    jae     .Lzdone
    vmovsd  %xmm7, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .Lzsca
.Lzdone:

    xorl    %r11d, %r11d            # k = 0
.L1k:
    # %rax = &B[k][0] = B + k*nj
    movq    %r11, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    # ymm2 = broadcast( alpha * A[i][k] )
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vbroadcastsd %xmm3, %ymm2

    movq    %r12, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    xorl    %edx, %edx
.L1vec:
    cmpq    %rcx, %rdx
    jae     .L1tail
    vmovupd (%rdi,%rdx), %ymm0      # tmp row
    vmovupd (%rax,%rdx), %ymm1      # B row
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx)
    addq    $32, %rdx
    jmp     .L1vec
.L1tail:
    shrq    $3, %rdx
.L1sca:
    cmpq    %r12, %rdx
    jae     .L1done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%rax,%rdx,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1     # low lane of xmm2 holds alpha*A[i][k]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L1sca
.L1done:
    addq    $8, %rsi                # next A element
    incq    %r11
    cmpq    %r13, %r11
    jl      .L1k
    incq    %r10
    cmpq    %rbp, %r10
    jl      .L1row

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq    (%rsp), %r13            # nl
    movq    96(%rsp), %r15          # C base
    movq    104(%rsp), %r9          # D base
    vbroadcastsd %xmm5, %ymm6        # beta in all lanes

    xorl    %r10d, %r10d            # i = 0
.L2row:
    # %rdi = &D[i][0] = D + i*nl
    movq    %r10, %rdi
    imulq   %r13, %rdi
    shlq    $3, %rdi
    addq    %r9, %rdi

    # Scale D row i by beta (vector part then scalar tail).
    movq    %r13, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    xorl    %edx, %edx
.L2bvec:
    cmpq    %rcx, %rdx
    jae     .L2btail
    vmovupd (%rdi,%rdx), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx)
    addq    $32, %rdx
    jmp     .L2bvec
.L2btail:
    shrq    $3, %rdx
.L2bsca:
    cmpq    %r13, %rdx
    jae     .L2bdone
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L2bsca
.L2bdone:

    # %rax = &tmp[i][0] = tmp + i*nj
    movq    %r10, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    addq    %r14, %rax

    xorl    %r11d, %r11d            # k = 0
.L2k:
    # ymm2 = broadcast( tmp[i][k] ), then advance to next k
    vbroadcastsd (%rax), %ymm2
    addq    $8, %rax

    # %rbx = &C[k][0] = C + k*nl
    movq    %r11, %rbx
    imulq   %r13, %rbx
    shlq    $3, %rbx
    addq    %r15, %rbx

    movq    %r13, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    xorl    %edx, %edx
.L2vec:
    cmpq    %rcx, %rdx
    jae     .L2tail
    vmovupd (%rdi,%rdx), %ymm0      # D row
    vmovupd (%rbx,%rdx), %ymm1      # C row
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx)
    addq    $32, %rdx
    jmp     .L2vec
.L2tail:
    shrq    $3, %rdx
.L2sca:
    cmpq    %r13, %rdx
    jae     .L2jend
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%rbx,%rdx,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1     # low lane of xmm2 holds tmp[i][k]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L2sca
.L2jend:
    incq    %r11
    cmpq    %r12, %r11
    jl      .L2k
    incq    %r10
    cmpq    %rbp, %r10
    jl      .L2row

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits

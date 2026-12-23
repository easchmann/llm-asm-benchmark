# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments (SysV AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B, C, D (in that order, each 8 bytes, above return address)
.text
.globl mm2
.type mm2,@function
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp        # 6 pushes (48) + 40 = 88, plus 8 return addr = 96 (16-aligned)

    # Load B, C, D from stack: after 6 pushes (48 bytes) + sub 40 = offset for original args
    # original return address was at rsp+0 before our pushes/sub.
    # after 6 pushes: ret addr at rsp+48. after sub $40: ret addr at rsp+88.
    movq    88+8(%rsp), %rbx    # B
    movq    88+16(%rsp), %r14  # C (temp use, will move)
    movq    88+24(%rsp), %rax  # D

    # Save everything into fixed registers / stack slots
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    # r8 = tmp, r9 = A already in place
    movq    %r14, 0(%rsp)     # C pointer saved to stack
    movq    %rax, 8(%rsp)     # D pointer saved to stack
    movsd   %xmm0, 16(%rsp)   # alpha
    movsd   %xmm1, 24(%rsp)   # beta
    movq    %r8,  32(%rsp)    # tmp pointer saved (r8/r9 will be reused as scratch)

    movq    %r9, %r15         # A -> r15 (stable)
    # tmp stays accessible via 32(%rsp); B is in %rbx

    # ---------- First loop nest: tmp[i*nj+j] = sum_k alpha*A[i,k]*B[k,j] ----------
    xorq    %rbp, %rbp        # i = 0
.Louter1:
    cmpq    %r10, %rbp
    jge     .Louter1_done

    xorq    %rcx, %rcx        # j = 0  (reuse rcx, nl already saved in r13)
.Linner1:
    cmpq    %r11, %rcx
    jge     .Linner1_done

    vxorpd  %xmm2, %xmm2, %xmm2    # sum = 0

    # A row base: A + i*nk
    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r15,%rax,8), %r8     # r8 = &A[i*nk]

    xorq    %rdx, %rdx             # k = 0
.Lk1:
    cmpq    %r12, %rdx
    jge     .Lk1_done

    vmovsd  (%r8,%rdx,8), %xmm3    # A[i*nk+k]

    # B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    vmovsd  (%rbx,%rax,8), %xmm4   # B[k*nj+j]

    vmulsd  %xmm4, %xmm3, %xmm3
    vmovsd  16(%rsp), %xmm5        # alpha
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rdx
    jmp     .Lk1
.Lk1_done:

    # store into tmp[i*nj+j]
    movq    32(%rsp), %r9          # tmp pointer
    movq    %rbp, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    vmovsd  %xmm2, (%r9,%rax,8)

    incq    %rcx
    jmp     .Linner1
.Linner1_done:
    incq    %rbp
    jmp     .Louter1
.Louter1_done:

    # ---------- Second loop nest: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i,k]*C[k,j] ----------
    movq    0(%rsp), %r14          # C
    movq    8(%rsp), %r9           # D
    movq    32(%rsp), %r15         # tmp (reuse r15, A not needed anymore)

    xorq    %rbp, %rbp             # i = 0
.Louter2:
    cmpq    %r10, %rbp
    jge     .Louter2_done

    xorq    %rcx, %rcx             # j = 0
.Linner2:
    cmpq    %r13, %rcx
    jge     .Linner2_done

    # D index = i*nl + j
    movq    %rbp, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    leaq    (%r9,%rax,8), %r8      # r8 = &D[i*nl+j]

    vmovsd  (%r8), %xmm2
    vmovsd  24(%rsp), %xmm5        # beta
    vmulsd  %xmm5, %xmm2, %xmm2    # D[i,j]*beta

    xorq    %rdx, %rdx             # k = 0
.Lk2:
    cmpq    %r11, %rdx
    jge     .Lk2_done

    # tmp[i*nj + k]
    movq    %rbp, %rax
    imulq   %r11, %rax
    addq    %rdx, %rax
    vmovsd  (%r15,%rax,8), %xmm3

    # C[k*nl + j]
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    vmovsd  (%r14,%rax,8), %xmm4

    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rdx
    jmp     .Lk2
.Lk2_done:

    vmovsd  %xmm2, (%r8)

    incq    %rcx
    jmp     .Linner2
.Linner2_done:
    incq    %rbp
    jmp     .Louter2
.Louter2_done:

    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mm2, .-mm2

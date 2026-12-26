# bicg: s = A^T * r, q = A * p
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = 8(%rsp)

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10        # r10 = r (7th argument)
    pushq   %rbx
    pushq   %r12
    movq    %rdi, %r12
    andq    $-4, %r12            # r12 = m rounded down to a multiple of 4

    # ------------------- q = A * p -------------------
    xorl    %eax, %eax           # i = 0
    movq    %rdx, %r11           # r11 = &A[i*m]
.Lq_outer:
    cmpq    %rsi, %rax
    jge     .Lq_done
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorl    %ebx, %ebx           # j = 0
.Lq_vec:
    cmpq    %r12, %rbx
    jge     .Lq_hsum
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%r9,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     .Lq_vec
.Lq_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lq_scalar:
    cmpq    %rdi, %rbx
    jge     .Lq_store
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     .Lq_scalar
.Lq_store:
    vmovsd  %xmm0, (%r8,%rax,8)  # q[i] = dot(A[i,:], p)
    leaq    (%r11,%rdi,8), %r11  # next row
    incq    %rax
    jmp     .Lq_outer
.Lq_done:

    # ------------------- s = 0 -------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ebx, %ebx
.Lz_vec:
    cmpq    %r12, %rbx
    jge     .Lz_scalar
    vmovupd %ymm0, (%rcx,%rbx,8)
    addq    $4, %rbx
    jmp     .Lz_vec
.Lz_scalar:
    cmpq    %rdi, %rbx
    jge     .Lz_done
    vmovsd  %xmm0, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .Lz_scalar
.Lz_done:

    # ------------------- s += A^T * r -------------------
    xorl    %eax, %eax           # i = 0
    movq    %rdx, %r11           # r11 = &A[i*m]
.Ls_outer:
    cmpq    %rsi, %rax
    jge     .Ls_done
    vbroadcastsd (%r10,%rax,8), %ymm2   # broadcast r[i]
    xorl    %ebx, %ebx           # j = 0
.Ls_vec:
    cmpq    %r12, %rbx
    jge     .Ls_scalar
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls_vec
.Ls_scalar:
    cmpq    %rdi, %rbx
    jge     .Ls_next
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .Ls_scalar
.Ls_next:
    leaq    (%r11,%rdi,8), %r11  # next row
    incq    %rax
    jmp     .Ls_outer
.Ls_done:

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits

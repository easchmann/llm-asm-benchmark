    .text
    .globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# System V: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
#          xmm0=alpha, xmm1=beta

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    # Save nj in r12 (preserved)
    movq    %rsi, %r12
    
    # rbx = nj & ~3  (number of full 4-column vector iterations)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta into ymm5
    vbroadcastsd %xmm1, %ymm5

    # Save row counter (ni) in r15
    movq    %rdi, %r15

row_loop:
    # ---- Scale C row by beta ----
    # Vector part
    xorl    %eax, %eax
.Lscale_vec:
    cmpq    %rbx, %rax
    jge     .Lscale_tail
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec

.Lscale_tail:
    cmpq    %r12, %rax
    jge     .Lscale_done
.Lscale_tail_loop:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscale_tail_loop
.Lscale_done:

    # ---- k-loop ----
    xorl    %r11d, %r11d          # k = 0
    movq    %r9, %r10             # r10 = row 0 of B

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm6     # broadcast s into ymm6

    # ---- Vector part: j < rbx (4 columns at a time) ----
    xorl    %eax, %eax
.Lb_vec:
    cmpq    %rbx, %rax
    jge     .Lb_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lb_vec

.Lb_scalar:
    cmpq    %r12, %rax
    jge     .Lb_done
.Lb_tail:
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lb_tail
.Lb_done:

    incq    %r11
    addq    %r12, %r10            # advance B row by nj (in elements)
    jmp     .Lk_loop
.Lk_done:

    # advance C row by 8*nj and A row by 8*nk
    movq    %r12, %r13
    shlq    $3, %r13
    addq    %r13, %rcx
    movq    %rdx, %r14
    shlq    $3, %r14
    addq    %r14, %r8

    decq    %r15
    jnz     row_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

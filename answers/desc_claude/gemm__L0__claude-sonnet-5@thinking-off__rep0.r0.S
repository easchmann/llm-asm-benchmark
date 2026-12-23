# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # align stack (7 pushes so far incl this -> keep 16-byte align)

    # Move args to stable registers
    movq    %rdi, %r10          # ni
    movq    %rsi, %r11          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # C base
    movq    %r8,  %r14          # A base
    movq    %r9,  %r15          # B base

    # Broadcast alpha/beta to ymm
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm8   # ymm8 = alpha x4
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm9   # ymm9 = beta x4
    vmovsd  %xmm0, %xmm10, %xmm10         # keep scalar alpha too (xmm10)
    movq    %rdi, %rdi                    # no-op
    vxorpd  %xmm10, %xmm10, %xmm10
    vmovsd  %xmm0, %xmm10, %xmm10         # xmm10 = alpha scalar
    vxorpd  %xmm11, %xmm11, %xmm11
    vmovsd  %xmm1, %xmm11, %xmm11         # xmm11 = beta scalar

    # byte strides
    movq    %r11, %rbx
    shlq    $3, %rbx            # rbx = nj*8
    movq    %r12, %rbp
    shlq    $3, %rbp            # rbp = nk*8

    xorq    %rcx, %rcx          # i = 0

.i_loop:
    cmpq    %r10, %rcx
    jge     .done

    # Crow = C + i*nj*8
    movq    %rcx, %rax
    imulq   %rbx, %rax
    addq    %r13, %rax
    movq    %rax, %r8           # r8 = Crow pointer (free to use, A/B bases in r14/r15)

    # Arow = A + i*nk*8
    movq    %rcx, %rax
    imulq   %rbp, %rax
    addq    %r14, %rax
    movq    %rax, %r9           # r9 = Arow pointer

    # ---- C[i,:] *= beta ----
    xorq    %rdx, %rdx          # j = 0
.beta_vec:
    movq    %r11, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .beta_tail
    vmovupd (%r8,%rdx,8), %ymm2
    vmulpd  %ymm9, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .beta_vec
.beta_tail:
    cmpq    %r11, %rdx
    jge     .beta_done
    vmovsd  (%r8,%rdx,8), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)
    incq    %rdx
    jmp     .beta_tail
.beta_done:

    # ---- for k in [0, nk): C[i,:] += alpha * A[i,k] * B[k,:] ----
    xorq    %rsi, %rsi          # k = 0  (nj value no longer needed via rsi; but we need nj! use different reg)
    jmp     .k_init

.k_init:
    # NOTE: we need nj for inner loop bound; nj is in r11, untouched. Good, rsi free to use as k.
    xorq    %rsi, %rsi          # k = 0
.k_loop:
    cmpq    %r12, %rsi
    jge     .k_done

    # a_ik = A[i*nk + k] = *(Arow + k*8)
    vmovsd  (%r9,%rsi,8), %xmm3
    vmulsd  %xmm10, %xmm3, %xmm3        # xmm3 = alpha * A[i,k]  (scalar)
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3 # ymm3 = broadcast(alpha*A[i,k])

    # Brow = B + k*nj*8
    movq    %rsi, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    movq    %rax, %rdi          # rdi = Brow pointer (ni no longer needed per-element; saved in r10)

    xorq    %rdx, %rdx          # j = 0
.j_vec:
    movq    %r11, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      .j_tail
    vmovupd (%rdi,%rdx,8), %ymm4        # B[k, j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4         # * alpha*A[i,k]
    vmovupd (%r8,%rdx,8), %ymm5         # C[i, j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r8,%rdx,8)
    addq    $4, %rdx
    jmp     .j_vec
.j_tail:
    cmpq    %r11, %rdx
    jge     .j_done
    vmovsd  (%rdi,%rdx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r8,%rdx,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rdx,8)
    incq    %rdx
    jmp     .j_tail
.j_done:

    incq    %rsi
    jmp     .k_loop
.k_done:

    incq    %rcx
    jmp     .i_loop

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm

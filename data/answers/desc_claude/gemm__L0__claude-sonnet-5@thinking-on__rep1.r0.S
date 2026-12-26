    .text
    .globl gemm
    .type gemm,@function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# Incoming (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ymm9 = beta broadcast to 4 lanes
    vbroadcastsd %xmm1, %ymm9

    movq    %rdi, %r10          # r10 = ni (outer counter)
    movq    %rcx, %r11          # r11 = Crow pointer (C + i*nj)
    movq    %r8,  %r12          # r12 = Arow pointer (A + i*nk)

    # njx8 = nj*8  -> r8 (A base no longer needed)
    leaq    (,%rsi,8), %r8
    # nkx8 = nk*8  -> rdi (ni already saved in r10)
    leaq    (,%rdx,8), %rdi

    # r9 = B base (unchanged), rsi = nj, rdx = nk kept as constants

.Li_loop:
    testq   %r10, %r10
    jz      .Li_done

    # ---------- C[i,:] *= beta ----------
    movq    %r11, %rax
    movq    %rsi, %rcx
.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail
    vmovupd (%rax), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec
.Lscale_tail:
    testq   %rcx, %rcx
    jz      .Lscale_done
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Lscale_tail
.Lscale_done:

    # ---------- k loop ----------
    movq    %rdx, %r13          # r13 = k counter = nk
    movq    %r9,  %r14          # r14 = Brow = B
    movq    %r12, %r15          # r15 = &A[i*nk + k]

.Lk_loop:
    testq   %r13, %r13
    jz      .Lk_done

    vmovsd  (%r15), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2      # xmm2 = alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm10       # ymm10 = t broadcast

    movq    %r11, %rax               # Crow pointer
    movq    %r14, %rbx               # Brow pointer
    movq    %rsi, %rcx               # j counter

.Lj_loop:
    cmpq    $4, %rcx
    jl      .Lj_tail
    vmovupd (%rax), %ymm1
    vmovupd (%rbx), %ymm2
    vmulpd  %ymm10, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %rbx
    subq    $4, %rcx
    jmp     .Lj_loop
.Lj_tail:
    testq   %rcx, %rcx
    jz      .Lj_done
    vmovsd  (%rax), %xmm1
    vmovsd  (%rbx), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rbx
    decq    %rcx
    jmp     .Lj_tail
.Lj_done:

    addq    $8, %r15            # next k: A element
    addq    %r8, %r14           # next k: Brow += nj*8
    decq    %r13
    jmp     .Lk_loop
.Lk_done:

    addq    %r8, %r11           # next i: Crow += nj*8
    addq    %rdi, %r12          # next i: Arow += nk*8
    decq    %r10
    jmp     .Li_loop

.Li_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm

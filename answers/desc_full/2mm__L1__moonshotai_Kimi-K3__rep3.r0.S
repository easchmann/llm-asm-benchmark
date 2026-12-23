    .text
    .globl  mm2
    .type   mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
# rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
# r8=tmp  r9=A    [rsp+8]=B  [rsp+16]=C  [rsp+24]=D   (at entry)
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r12          # B
    movq    64(%rsp), %r13          # C
    movq    72(%rsp), %r14          # D  (current row pointer, advanced per i)

    vbroadcastsd %xmm0, %ymm4       # alpha in all lanes
    vbroadcastsd %xmm1, %ymm5       # beta  in all lanes

    xorl    %ebx, %ebx              # i = 0
.Lrow:
    # ---------------- phase 1: tmp[i][:] = alpha * A[i][:] * B ----------------
    leaq    (,%rsi,8), %r15         # B row stride = nj*8
    xorl    %ebp, %ebp              # j = 0
.Lp1v:                              # vector loop over columns j (4 at a time)
    movq    %rsi, %rax
    andq    $-4, %rax               # nj rounded down to multiple of 4
    cmpq    %rax, %rbp
    jge     .Lp1s
    movq    %rdx, %rax              # k = nk
    leaq    (%r12,%rbp,8), %r10     # &B[k][j], advances by nj*8
    movq    %r9, %r11               # &A[i][k], advances by 8
    vxorpd  %ymm3, %ymm3, %ymm3
.Lp1k:
    vbroadcastsd (%r11), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $8, %r11
    addq    %r15, %r10
    decq    %rax
    jnz     .Lp1k
    vmulpd  %ymm4, %ymm3, %ymm3     # alpha * acc
    vmovupd %ymm3, (%r8,%rbp,8)     # tmp[i][j..j+3]
    addq    $4, %rbp
    jmp     .Lp1v
.Lp1s:                              # scalar remainder columns
    cmpq    %rsi, %rbp
    jge     .Lp1done
    movq    %rdx, %rax              # k = nk
    leaq    (%r12,%rbp,8), %r10
    movq    %r9, %r11
    vxorpd  %xmm3, %xmm3, %xmm3
.Lp1sk:
    vmovsd  (%r11), %xmm0
    vmulsd  (%r10), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $8, %r11
    addq    %r15, %r10
    decq    %rax
    jnz     .Lp1sk
    vmulsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbp,8)
    addq    $1, %rbp
    jmp     .Lp1s
.Lp1done:

    # ------------- phase 2: D[i][:] = beta*D[i][:] + tmp[i][:] * C -------------
    leaq    (,%rcx,8), %r15         # C row stride = nl*8
    xorl    %ebp, %ebp              # j = 0
.Lp2v:                              # vector loop over columns j (4 at a time)
    movq    %rcx, %rax
    andq    $-4, %rax               # nl rounded down to multiple of 4
    cmpq    %rax, %rbp
    jge     .Lp2s
    movq    %rsi, %rax              # k = nj
    leaq    (%r13,%rbp,8), %r10     # &C[k][j], advances by nl*8
    movq    %r8, %r11               # &tmp[i][k], advances by 8
    vxorpd  %ymm3, %ymm3, %ymm3
.Lp2k:
    vbroadcastsd (%r11), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $8, %r11
    addq    %r15, %r10
    decq    %rax
    jnz     .Lp2k
    vmovupd (%r14,%rbp,8), %ymm2    # D[i][j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2     # beta * D
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rbp,8)
    addq    $4, %rbp
    jmp     .Lp2v
.Lp2s:                              # scalar remainder columns
    cmpq    %rcx, %rbp
    jge     .Lp2done
    movq    %rsi, %rax              # k = nj
    leaq    (%r13,%rbp,8), %r10
    movq    %r8, %r11
    vxorpd  %xmm3, %xmm3, %xmm3
.Lp2sk:
    vmovsd  (%r11), %xmm0
    vmulsd  (%r10), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $8, %r11
    addq    %r15, %r10
    decq    %rax
    jnz     .Lp2sk
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rbp,8)
    addq    $1, %rbp
    jmp     .Lp2s
.Lp2done:

    # advance row pointers
    leaq    (%r8,%rsi,8), %r8       # tmp += nj
    leaq    (%r9,%rdx,8), %r9       # A   += nk
    leaq    (%r14,%rcx,8), %r14     # D   += nl
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lrow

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

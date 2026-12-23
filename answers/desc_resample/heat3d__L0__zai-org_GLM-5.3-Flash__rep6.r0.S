# heat3d - x86-64 (System V ABI, GNU/AT&T syntax)
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 7-point stencil, vectorized with AVX (4 doubles per iteration),
# remainder handled scalarily.  The computation order of the C code
# is reproduced exactly (per axis: (neigh - 2*c) + neigh, scaled by
# 0.125, accumulated, finally + c), so results match the scalar
# reference bit-for-bit under the same evaluation order.

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125

    .text

# ---------------------------------------------------------------
# STENCIL SRC, DST :  DST(i,j,k) = stencil of SRC, interior only
# clobbers: rax, rcx, rdx, rdi, rsi, r8-r11, r14, r15, ymm0-ymm6
# preserves: rbx, rbp, r12, r13
# ---------------------------------------------------------------
.macro STENCIL SRC, DST
    movq    %rbp, %rax
    shlq    $3, %rax                 # n*8      (row stride, bytes)
    subq    $24, %rsp
    movq    %rax, (%rsp)             # [rsp]    = row stride
    imulq   %rbp, %rax               # n*n*8    (plane stride, bytes)
    movq    %rax, 8(%rsp)            # [rsp+8]  = plane stride
    movq    %rbp, %rax
    subq    $2, %rax
    movq    %rax, 16(%rsp)           # [rsp+16] = number of i iterations (n-2)

    movq    \SRC, %r14
    movq    \DST, %r15
    addq    8(%rsp), %r14            # src plane base for i = 1
    addq    8(%rsp), %r15            # dst plane base for i = 1

    vmovapd .LC0(%rip), %ymm4        # ymm4 = 0.125 broadcast

.Li\@:
    movq    %r15, %rdx
    addq    (%rsp), %rdx             # dst row base for j = 1
    movq    %r14, %r8
    addq    (%rsp), %r8              # center row base for j = 1
    movq    %rbp, %rsi
    subq    $2, %rsi                 # number of j iterations (n-2)

.Lj\@:
    # row pointers for the 5 source rows + dst row at current (i,j)
    movq    %r8, %r9
    addq    8(%rsp), %r9             # r9 = src(i+1, j)
    movq    %r8, %r10
    subq    8(%rsp), %r10            # r10 = src(i-1, j)
    movq    %r8, %r11
    addq    (%rsp), %r11             # r11 = src(i, j+1)
    movq    %r8, %rax
    subq    (%rsp), %rax             # rax = src(i, j-1)

    movq    $1, %rcx                 # k index
    leaq    -4(%rbp), %rdi           # vector limit: rcx <= n-5

.Lv\@:
    cmpq    %rcx, %rdi
    jge     .Lvd\@
    vmovupd (%r8,%rcx,8), %ymm0      # c
    vaddpd  %ymm0, %ymm0, %ymm6      # 2c
    vmovupd (%r9,%rcx,8), %ymm1      # A(i+1,j,k)
    vsubpd  %ymm6, %ymm1, %ymm1
    vmovupd (%r10,%rcx,8), %ymm2     # A(i-1,j,k)
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1      # t1 = 0.125 * (...)
    vmovupd (%r11,%rcx,8), %ymm2     # A(i,j+1,k)
    vsubpd  %ymm6, %ymm2, %ymm2
    vmovupd (%rax,%rcx,8), %ymm3     # A(i,j-1,k)
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2      # t2
    vaddpd  %ymm2, %ymm1, %ymm1      # t1 + t2
    vmovupd 8(%r8,%rcx,8), %ymm2     # A(i,j,k+1)
    vsubpd  %ymm6, %ymm2, %ymm2
    vmovupd -8(%r8,%rcx,8), %ymm3    # A(i,j,k-1)
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2      # t3
    vaddpd  %ymm2, %ymm1, %ymm1      # t1 + t2 + t3
    vaddpd  %ymm0, %ymm1, %ymm1      # + A(i,j,k)
    vmovupd %ymm1, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lv\@
.Lvd\@:
    leaq    -1(%rbp), %rdi           # scalar limit: rcx <= n-2
.Ls\@:
    cmpq    %rcx, %rdi
    jge     .Lsd\@
    vmovsd  (%r8,%rcx,8), %xmm0      # c
    vaddsd  %xmm0, %xmm0, %xmm6      # 2c
    vmovsd  (%r9,%rcx,8), %xmm1      # A(i+1,j,k)
    vsubsd  %xmm6, %xmm1, %xmm1
    vmovsd  (%r10,%rcx,8), %xmm2     # A(i-1,j,k)
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1      # t1
    vmovsd  (%r11,%rcx,8), %xmm2     # A(i,j+1,k)
    vsubsd  %xmm6, %xmm2, %xmm2
    vmovsd  (%rax,%rcx,8), %xmm3     # A(i,j-1,k)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2      # t2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%r8,%rcx,8), %xmm2     # A(i,j,k+1)
    vsubsd  %xmm6, %xmm2, %xmm2
    vmovsd  -8(%r8,%rcx,8), %xmm3    # A(i,j,k-1)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2      # t3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1      # + A(i,j,k)
    vmovsd  %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Ls\@
.Lsd\@:
    addq    (%rsp), %r8              # advance center row
    addq    (%rsp), %rdx             # advance dst row
    decq    %rsi
    jnz     .Lj\@

    addq    8(%rsp), %r14            # advance src plane
    addq    8(%rsp), %r15            # advance dst plane
    decq    16(%rsp)
    jnz     .Li\@

    addq    $24, %rsp
.endm

# ---------------------------------------------------------------
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx               # tsteps
    movq    %rsi, %rbp               # n
    movq    %rdx, %r12               # A
    movq    %rcx, %r13               # B

.Ltloop:
    STENCIL %r12, %r13               # B <- stencil(A)
    STENCIL %r13, %r12               # A <- stencil(B)
    decq    %rbx
    jnz     .Ltloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

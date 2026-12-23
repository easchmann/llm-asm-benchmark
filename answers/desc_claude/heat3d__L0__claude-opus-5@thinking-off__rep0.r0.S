    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per interior point:
#   dst(i,j,k) = 0.125*(src(i+1,j,k)+src(i-1,j,k)
#                      +src(i,j+1,k)+src(i,j-1,k)
#                      +src(i,j,k+1)+src(i,j,k-1))
#              + (1.0 - 6*0.125)*src(i,j,k)
#            = 0.125*sum6 - 0.25*center
# Phase 1: src=A dst=B.  Phase 2: src=B dst=A.  Repeated tsteps times.

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $176, %rsp

    cmpq    $3, %rsi                # n < 3 -> no interior points
    jl      .Ldone
    testq   %rdi, %rdi              # tsteps <= 0 -> nothing
    jle     .Ldone

    movq    %rdi, -8(%rbp)          # timesteps remaining
    movq    %rsi, -16(%rbp)         # n
    movq    %rdx, -24(%rbp)         # A
    movq    %rcx, -32(%rbp)         # B

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, -40(%rbp)         # sj = 8*n          (j stride, bytes)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, -48(%rbp)         # si = 8*n*n        (i stride, bytes)

    movq    %rsi, %rax
    subq    $2, %rax                # kcount = n-2 >= 1
    movq    %rax, %rbx
    andq    $-4, %rbx
    movq    %rbx, -64(%rbp)         # kvec  = kcount & ~3
    shlq    $3, %rbx
    movq    %rbx, -128(%rbp)        # byte offset where the scalar tail starts
    movq    %rax, %rbx
    andq    $3, %rbx
    movq    %rbx, -72(%rbp)         # ktail = kcount & 3

    movq    %rsi, %rax              # byte offset of element (1,1,1)
    incq    %rax                    # (n+1)
    imulq   %rsi, %rax              # (n+1)*n
    incq    %rax                    # (n+1)*n + 1
    shlq    $3, %rax
    movq    %rax, -88(%rbp)

    vbroadcastsd .Lc125(%rip), %ymm14       # 0.125
    vbroadcastsd .Lcm25(%rip), %ymm15       # -0.25

.Ltstep:
    movq    -24(%rbp), %r8          # src = A
    movq    -32(%rbp), %r9          # dst = B
    call    .Lsweep

    movq    -32(%rbp), %r8          # src = B
    movq    -24(%rbp), %r9          # dst = A
    call    .Lsweep

    decq    -8(%rbp)
    jne     .Ltstep

    vzeroupper
.Ldone:
    addq    $176, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ------------------------------------------------------------------
# Local sweep block (internal control flow only; no external calls).
#   in: r8 = src base, r9 = dst base
#   uses the frame slots set up above; preserves ymm14/ymm15.
# ------------------------------------------------------------------
.Lsweep:
    movq    -40(%rbp), %r13         # sj
    movq    -48(%rbp), %r14         # si

    movq    -16(%rbp), %rax
    subq    $2, %rax
    movq    %rax, -80(%rbp)         # i count = n-2

    movq    %r8, %r10
    addq    -88(%rbp), %r10         # src -> (1,1,1)
    movq    %r9, %r11
    addq    -88(%rbp), %r11         # dst -> (1,1,1)

    .p2align 4
.Li_loop:
    movq    -16(%rbp), %rax
    subq    $2, %rax
    movq    %rax, -104(%rbp)        # j count = n-2

    movq    %r10, -112(%rbp)        # start of this i-plane (src)
    movq    %r11, -120(%rbp)        # start of this i-plane (dst)

    .p2align 4
.Lj_loop:
    movq    %r10, %rax              # center row, at k = 1
    movq    %r11, %rdi              # dst row,    at k = 1

    movq    %rax, %r12
    subq    %r14, %r12              # row (i-1, j)
    movq    %rax, %rbx
    addq    %r14, %rbx              # row (i+1, j)
    movq    %rax, %rcx
    subq    %r13, %rcx              # row (i, j-1)
    movq    %rax, %rsi
    addq    %r13, %rsi              # row (i, j+1)

    movq    -64(%rbp), %r15         # kvec
    xorl    %edx, %edx              # byte offset in row
    testq   %r15, %r15
    je      .Lk_tail_entry

    .p2align 4
.Lk_vec:
    vmovupd (%rax,%rdx), %ymm1              # center
    vmovupd 8(%rax,%rdx), %ymm2             # k+1
    vaddpd  -8(%rax,%rdx), %ymm2, %ymm2     # + k-1
    vmovupd (%rbx,%rdx), %ymm3              # i+1
    vaddpd  (%r12,%rdx), %ymm3, %ymm3       # + i-1
    vmovupd (%rsi,%rdx), %ymm4              # j+1
    vaddpd  (%rcx,%rdx), %ymm4, %ymm4       # + j-1
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2             # sum of 6 neighbors

    vmulpd  %ymm14, %ymm2, %ymm2            #  0.125 * sum6
    vmulpd  %ymm15, %ymm1, %ymm1            # -0.25  * center
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rdx)

    addq    $32, %rdx
    subq    $4, %r15
    jne     .Lk_vec

.Lk_tail_entry:
    movq    -72(%rbp), %r15         # ktail
    testq   %r15, %r15
    je      .Lk_done
    movq    -128(%rbp), %rdx        # resume at first untouched k

    .p2align 4
.Lk_tail:
    vmovsd  (%rax,%rdx), %xmm1              # center
    vmovsd  8(%rax,%rdx), %xmm2             # k+1
    vaddsd  -8(%rax,%rdx), %xmm2, %xmm2     # + k-1
    vmovsd  (%rbx,%rdx), %xmm3              # i+1
    vaddsd  (%r12,%rdx), %xmm3, %xmm3       # + i-1
    vmovsd  (%rsi,%rdx), %xmm4              # j+1
    vaddsd  (%rcx,%rdx), %xmm4, %xmm4       # + j-1
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2

    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rdx)

    addq    $8, %rdx
    decq    %r15
    jne     .Lk_tail

.Lk_done:
    addq    %r13, %r10              # next j
    addq    %r13, %r11
    decq    -104(%rbp)
    jne     .Lj_loop

    movq    -112(%rbp), %r10        # next i plane
    addq    %r14, %r10
    movq    -120(%rbp), %r11
    addq    %r14, %r11
    decq    -80(%rbp)
    jne     .Li_loop

    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lcm25:
    .double -0.25

    .section .note.GNU-stack,"",@progbits

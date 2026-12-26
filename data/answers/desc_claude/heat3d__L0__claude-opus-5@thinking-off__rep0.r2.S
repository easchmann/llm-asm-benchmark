    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per interior point:
#   dst(i,j,k) = 0.125*( src(i+1,j,k)+src(i-1,j,k)
#                      + src(i,j+1,k)+src(i,j-1,k)
#                      + src(i,j,k+1)+src(i,j,k-1) )
#              + (1.0 - 6*0.125) * src(i,j,k)
#              = 0.125*sum6 - 0.25*center
#
# Phase 1: src=A dst=B.  Phase 2: src=B dst=A.  Repeated tsteps times.

# ---------------- stack frame slot offsets (rsp-relative) -------
    .set    SJ,      0          # 8*n
    .set    SI,      8          # 8*n*n
    .set    OFF111,  16         # byte offset of element (1,1,1)
    .set    KVEC,    24         # k iterations done by the vector loop
    .set    KTAIL,   32         # leftover k iterations (0..3)
    .set    TAILOFF, 40         # byte offset where the tail starts
    .set    IDELTA,  48         # si - (n-2)*sj
    .set    ICNT,    56
    .set    JCNT,    64
    .set    TREM,    72
    .set    PA,      80
    .set    PB,      88
    .set    NM2,     96         # n-2
    .set    FRAME,   112

# ---------------------------------------------------------------
# SWEEP macro: one full i/j/k pass over the interior.
#
#   \sp = register holding src base pointer (read once, not modified)
#   \dp = register holding dst base pointer (read once, not modified)
#
# Register usage inside the macro (all callee-saved ones are saved
# by the prologue, and none of them is needed by the caller):
#   r8  = src row pointer at (i, j, 1)      (center)
#   r9  = dst row pointer at (i, j, 1)
#   r10 = src (i-1, j, 1)
#   r11 = src (i+1, j, 1)
#   rbx = src (i, j-1, 1)
#   rbp = src (i, j+1, 1)
#   r12 = byte offset inside the row (k index * 8)
#   r13 = remaining k iterations
#   r14 = si (8*n*n)
#   r15 = sj (8*n)
#   rax, rcx, rdx = scratch
#   ymm0-ymm5 scratch, ymm14 = 0.125, ymm15 = -0.25
# ---------------------------------------------------------------
.macro SWEEP sp, dp, tag
    movq    SI(%rsp), %r14
    movq    SJ(%rsp), %r15

    movq    NM2(%rsp), %rax
    movq    %rax, ICNT(%rsp)            # i count = n-2  (>= 1)

    movq    \sp, %r8
    addq    OFF111(%rsp), %r8           # src -> (1,1,1)
    movq    \dp, %r9
    addq    OFF111(%rsp), %r9           # dst -> (1,1,1)

    .p2align 4
.Li_loop\tag:
    movq    NM2(%rsp), %rax
    movq    %rax, JCNT(%rsp)            # j count = n-2  (>= 1)

    .p2align 4
.Lj_loop\tag:
    # Build the five neighbour row pointers for this (i,j) line at k=1.
    movq    %r8, %r10
    subq    %r14, %r10                  # (i-1, j, 1)
    movq    %r8, %r11
    addq    %r14, %r11                  # (i+1, j, 1)
    movq    %r8, %rbx
    subq    %r15, %rbx                  # (i, j-1, 1)
    movq    %r8, %rbp
    addq    %r15, %rbp                  # (i, j+1, 1)

    movq    KVEC(%rsp), %r13
    testq   %r13, %r13
    je      .Lk_tail_start\tag

    xorl    %r12d, %r12d                # byte offset within the row

    .p2align 4
.Lk_vec\tag:
    vmovupd (%r8,%r12), %ymm1                   # center
    vmovupd 8(%r8,%r12), %ymm2                  # k+1
    vaddpd  -8(%r8,%r12), %ymm2, %ymm2          # + k-1
    vmovupd (%r11,%r12), %ymm3                  # i+1
    vaddpd  (%r10,%r12), %ymm3, %ymm3           # + i-1
    vmovupd (%rbp,%r12), %ymm4                  # j+1
    vaddpd  (%rbx,%r12), %ymm4, %ymm4           # + j-1
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2                 # sum of 6 neighbours
    vmulpd  %ymm14, %ymm2, %ymm2                #  0.125 * sum6
    vmulpd  %ymm15, %ymm1, %ymm1                # -0.25  * center
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%r12)

    addq    $32, %r12
    subq    $4, %r13
    jne     .Lk_vec\tag

.Lk_tail_start\tag:
    movq    KTAIL(%rsp), %r13
    testq   %r13, %r13
    je      .Lk_done\tag
    movq    TAILOFF(%rsp), %r12         # 0 when there was no vector part

    .p2align 4
.Lk_scalar\tag:
    vmovsd  (%r8,%r12), %xmm1                   # center
    vmovsd  8(%r8,%r12), %xmm2                  # k+1
    vaddsd  -8(%r8,%r12), %xmm2, %xmm2          # + k-1
    vmovsd  (%r11,%r12), %xmm3                  # i+1
    vaddsd  (%r10,%r12), %xmm3, %xmm3           # + i-1
    vmovsd  (%rbp,%r12), %xmm4                  # j+1
    vaddsd  (%rbx,%r12), %xmm4, %xmm4           # + j-1
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r12)

    addq    $8, %r12
    decq    %r13
    jne     .Lk_scalar\tag

.Lk_done\tag:
    addq    %r15, %r8                   # next j line
    addq    %r15, %r9
    decq    JCNT(%rsp)
    jne     .Lj_loop\tag

    # We are now at (i, n-1, 1); move to (i+1, 1, 1):
    #   delta = si - (n-2)*sj
    addq    IDELTA(%rsp), %r8
    addq    IDELTA(%rsp), %r9
    decq    ICNT(%rsp)
    jne     .Li_loop\tag
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAME, %rsp

    cmpq    $3, %rsi                    # n < 3 -> no interior points
    jl      .Ldone
    testq   %rdi, %rdi                  # tsteps <= 0 -> nothing to do
    jle     .Ldone

    movq    %rdi, TREM(%rsp)            # timesteps remaining
    movq    %rdx, PA(%rsp)              # A
    movq    %rcx, PB(%rsp)              # B

    movq    %rsi, %rax                  # sj = 8*n
    shlq    $3, %rax
    movq    %rax, SJ(%rsp)
    movq    %rax, %rcx                  # keep sj in rcx for later

    movq    %rsi, %rax                  # si = 8*n*n
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, SI(%rsp)

    movq    %rsi, %rdx
    subq    $2, %rdx                    # n-2 >= 1
    movq    %rdx, NM2(%rsp)

    movq    %rdx, %r8                   # (n-2)*sj
    imulq   %rcx, %r8
    subq    %r8, %rax                   # si - (n-2)*sj
    movq    %rax, IDELTA(%rsp)

    movq    %rsi, %rax                  # byte offset of (1,1,1)
    incq    %rax                        #   = ((n+1)*n + 1) * 8
    imulq   %rsi, %rax
    incq    %rax
    shlq    $3, %rax
    movq    %rax, OFF111(%rsp)

    # Split the k range (length n-2) into a 4-wide vector part and a tail.
    movq    %rdx, %rax                  # n-2
    movq    %rax, %rbx
    andq    $-4, %rbx                   # vector count (multiple of 4)
    movq    %rbx, KVEC(%rsp)
    movq    %rbx, %r8
    shlq    $3, %r8
    movq    %r8, TAILOFF(%rsp)          # byte offset of the tail
    andq    $3, %rax
    movq    %rax, KTAIL(%rsp)           # 0..3

    vbroadcastsd .Lc125(%rip), %ymm14   #  0.125
    vbroadcastsd .Lcm25(%rip), %ymm15   # -0.25

    .p2align 4
.Ltstep:
    movq    PA(%rsp), %rax              # phase 1: src = A, dst = B
    movq    PB(%rsp), %rcx
    SWEEP   %rax, %rcx, _ab

    movq    PB(%rsp), %rax              # phase 2: src = B, dst = A
    movq    PA(%rsp), %rcx
    SWEEP   %rax, %rcx, _ba

    decq    TREM(%rsp)
    jne     .Ltstep

    vzeroupper
.Ldone:
    addq    $FRAME, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lcm25:
    .double -0.25

    .section .note.GNU-stack,"",@progbits

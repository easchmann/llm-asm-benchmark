    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp               # locals: -8..-64(%rbp)

    testq   %rdi, %rdi
    jle     .Lepilogue
    cmpq    $3, %rsi
    jl      .Lepilogue

    # Persistent registers:
    #   r15 = tsteps counter
    #   r14 = n
    #   rbx = A
    #   r12 = B
    #   r13 = n*n*8  (plane stride, bytes)
    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %rbx
    movq    %rcx, %r12

    movq    %r14, %r13
    imulq   %r14, %r13
    shlq    $3, %r13                # r13 = n*n*8

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -8(%rbp)          # row stride bytes = n*8

    movq    %r14, %rax
    subq    $2, %rax
    movq    %rax, -16(%rbp)         # n-2  (>= 1)

    # Constants
    movq    $0x3fc0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm14
    movq    $0xc000000000000000, %rax   # -2.0
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15

.Ltime_loop:
    # ---- Phase 1: B <- f(A) ----
    movq    %rbx, %r8               # src = A
    movq    %r12, %r9               # dst = B
    movq    $0, -24(%rbp)           # phase marker
    jmp     .Lsweep

.Lphase2:
    # ---- Phase 2: A <- f(B) ----
    movq    %r12, %r8               # src = B
    movq    %rbx, %r9               # dst = A
    movq    $1, -24(%rbp)
    jmp     .Lsweep

.Lphase_end:
    decq    %r15
    jnz     .Ltime_loop
    jmp     .Lepilogue

# ---------------------------------------------------------------------
# Sweep over interior points: i,j,k in [1, n-2]
#   r8  = src base, r9 = dst base
#   r13 = n*n*8, -8(%rbp) = n*8, -16(%rbp) = n-2
#   locals: -32 i counter, -40 j counter, -48 plane offset, -56 row offset
# ---------------------------------------------------------------------
.Lsweep:
    movq    -16(%rbp), %rax
    movq    %rax, -32(%rbp)         # i counter
    movq    %r13, -48(%rbp)         # byte offset of plane i=1

.Li_loop:
    movq    -16(%rbp), %rax
    movq    %rax, -40(%rbp)         # j counter
    movq    -48(%rbp), %rax
    addq    -8(%rbp), %rax
    movq    %rax, -56(%rbp)         # byte offset of row (i, j=1)

.Lj_loop:
    movq    -56(%rbp), %rax
    leaq    8(%r8,%rax), %rdx       # rdx = &src[(i*n+j)*n + 1]
    leaq    8(%r9,%rax), %rcx       # rcx = &dst[(i*n+j)*n + 1]

    movq    -8(%rbp), %r10          # r10 = row stride bytes
    movq    -16(%rbp), %r11         # r11 = remaining k count = n-2

    cmpq    $4, %r11
    jb      .Lk_scalar

.Lk_vec:
    movq    %rdx, %rdi
    subq    %r13, %rdi              # center - plane
    movq    %rdx, %rsi
    subq    %r10, %rsi              # center - row

    vmovupd (%rdx), %ymm0                   # c
    vmulpd  %ymm15, %ymm0, %ymm1            # -2*c

    vmovupd (%rdx,%r13), %ymm2              # c + nn
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdi), %ymm2, %ymm2            # + c - nn
    vmulpd  %ymm14, %ymm2, %ymm2

    vmovupd (%rdx,%r10), %ymm3              # c + n
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rsi), %ymm3, %ymm3            # + c - n
    vmulpd  %ymm14, %ymm3, %ymm3

    vmovupd 8(%rdx), %ymm4                  # c + 1
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rdx), %ymm4, %ymm4          # + c - 1
    vmulpd  %ymm14, %ymm4, %ymm4

    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lk_vec

.Lk_scalar:
    testq   %r11, %r11
    jz      .Lk_done

.Lk_s_loop:
    movq    %rdx, %rdi
    subq    %r13, %rdi
    movq    %rdx, %rsi
    subq    %r10, %rsi

    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1

    vmovsd  (%rdx,%r13), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2

    vmovsd  (%rdx,%r10), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3

    vmovsd  8(%rdx), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rdx), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4

    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     .Lk_s_loop

.Lk_done:
    movq    -8(%rbp), %rax
    addq    %rax, -56(%rbp)         # advance to next j row
    decq    -40(%rbp)
    jnz     .Lj_loop

    movq    %r13, %rax
    addq    %rax, -48(%rbp)         # advance to next i plane
    decq    -32(%rbp)
    jnz     .Li_loop

    cmpq    $0, -24(%rbp)
    je      .Lphase2
    jmp     .Lphase_end

.Lepilogue:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits

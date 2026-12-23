    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    cmpq    $1, %rdi
    jl      .Ldone                  # tsteps < 1 : nothing to do
    cmpq    $3, %rsi
    jl      .Ldone                  # n < 3 : no interior points

    # number of sweeps = 2 * tsteps
    leaq    (%rdi,%rdi), %rax
    movq    %rax, 0(%rsp)

    movq    %rdx, 8(%rsp)           # src = A
    movq    %rcx, 16(%rsp)          # dst = B

    movq    %rsi, %rax
    shlq    $3, %rax                # sj = n*8
    movq    %rax, 24(%rsp)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax                # si = n*n*8
    movq    %rax, 32(%rsp)
    leaq    -2(%rsi), %rax          # n-2  (interior count)
    movq    %rax, 40(%rsp)

    leaq    -1(%rsi), %r14
    shlq    $3, %r14                # vend = (n-1)*8  (exclusive byte end for k)
    leaq    -32(%r14), %r15         # vlimit = vend - 32

    vbroadcastsd    .LC2(%rip), %ymm13      # 2.0
    vbroadcastsd    .LC0125(%rip), %ymm14   # 0.125

# ---------------------------------------------------------------- sweeps
.Lsweep:
    movq    8(%rsp), %r8            # src
    movq    16(%rsp), %r9           # dst
    movq    32(%rsp), %rcx          # si
    movq    24(%rsp), %rdx          # sj
    addq    %rcx, %r8
    addq    %rdx, %r8               # &src[1][1][0]
    addq    %rcx, %r9
    addq    %rdx, %r9               # &dst[1][1][0]
    movq    %r8, %rbx               # row base for current i (src)
    movq    %r9, %rbp               # row base for current i (dst)
    movq    40(%rsp), %rsi          # i counter

.Liloop:
    movq    40(%rsp), %rdi          # j counter
    movq    %rbx, %r8               # p  (src row, k = 0)
    movq    %rbp, %r9               # q  (dst row, k = 0)

.Ljloop:
    leaq    (%r8,%rcx), %r10        # p + si      (i+1)
    movq    %r8, %r11
    subq    %rcx, %r11              # p - si      (i-1)
    leaq    (%r8,%rdx), %r12        # p + sj      (j+1)
    movq    %r8, %r13
    subq    %rdx, %r13              # p - sj      (j-1)

    movl    $8, %eax                # byte offset of k = 1
    cmpq    %r15, %rax
    jg      .Ltail

    .p2align 4
.Lvloop:
    vmovupd (%r8,%rax), %ymm0               # c
    vmulpd  %ymm13, %ymm0, %ymm1            # 2*c
    vmovupd (%r10,%rax), %ymm2              # i+1
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r11,%rax), %ymm2, %ymm2       # t1
    vmovupd (%r12,%rax), %ymm3              # j+1
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r13,%rax), %ymm3, %ymm3       # t2
    vmovupd 8(%r8,%rax), %ymm4              # k+1
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r8,%rax), %ymm4, %ymm4      # t3
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm5
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r9,%rax)
    addq    $32, %rax
    cmpq    %r15, %rax
    jle     .Lvloop

.Ltail:
    cmpq    %r14, %rax
    jge     .Ljnext

    .p2align 4
.Lsloop:
    vmovsd  (%r8,%rax), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm1
    vmovsd  (%r10,%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rax), %xmm2, %xmm2
    vmovsd  (%r12,%rax), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r13,%rax), %xmm3, %xmm3
    vmovsd  8(%r8,%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r8,%rax), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm5
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%rax)
    addq    $8, %rax
    cmpq    %r14, %rax
    jl      .Lsloop

.Ljnext:
    addq    %rdx, %r8
    addq    %rdx, %r9
    decq    %rdi
    jnz     .Ljloop

    addq    %rcx, %rbx
    addq    %rcx, %rbp
    decq    %rsi
    jnz     .Liloop

    # swap src and dst for the next sweep
    movq    8(%rsp), %rax
    movq    16(%rsp), %rdx
    movq    %rdx, 8(%rsp)
    movq    %rax, 16(%rsp)

    decq    0(%rsp)
    jnz     .Lsweep

    vzeroupper
.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC2:
    .double 2.0
.LC0125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits

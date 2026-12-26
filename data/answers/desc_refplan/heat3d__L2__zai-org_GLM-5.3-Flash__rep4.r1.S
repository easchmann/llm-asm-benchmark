# heat3d - explicit 3-D heat equation stencil, GNU as, AT&T syntax, System V ABI
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Registers (System V):
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# After the prologue:
#   rdi = half-step counter (2*tsteps)
#   rdx / rcx = source / destination base, swapped after each half-step
#   rsi = 8n        (row  stride, bytes)
#   r15 = 8*n*n     (plane stride, bytes)
#   r8  = n-2       (last interior index per axis / scalar-tail k limit)
#   r11 = 1 + ((n-2) & -4)   (one past the end of the 4-wide vector run over k)
#   rbx = source line (i-1, j)   rax = source line (i, j)   rbp = source line (i+1, j)
#   r12 = source line (i, j-1)                              r13 = source line (i, j+1)
#   r14 = destination line (i, j)
#   r9 = j counter, r10 = k, [rsp] = i*plane (byte offset), [rsp+8] = (n-2)*plane
#   ymm15 = 0.125 broadcast, ymm0-ymm5 = temporaries
#
# Note: the plan's register list has no register left for the 8*n row stride
# while all six line pointers are live, so the outer i-loop bookkeeping is kept
# in stack slots and rsi permanently holds 8*n.

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # r8 = n - 2 (last interior index per axis)
    leaq    -2(%rsi), %r8
    # rsi = 8n (row stride in bytes)
    movq    %rsi, %rax          # rax = n
    salq    $3, %rsi            # rsi = 8n
    imulq   %rsi, %rax          # rax = 8*n*n
    movq    %rax, %r15          # r15 = plane stride in bytes
    # [rsp+8] = (n-2)*plane : byte offset of the last interior i-plane
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    %rax, 8(%rsp)
    # r11 = 1 + ((n-2) & -4) : one past the end of the vector part over k
    movq    %r8, %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    addq    %rdi, %rdi          # two half-steps per time step

    # ymm15 = 0.125 broadcast
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf:                         # rdx = source, rcx = destination
    movq    %r15, (%rsp)        # [rsp] = plane*1  (i = 1)
.Li:
    movq    (%rsp), %rax        # rax = i*plane (byte offset of this i-plane)
    addq    %r15, (%rsp)        # advance to the next i
    leaq    (%rdx,%rax,1), %rbx # rbx = &src[i][0][0]
    leaq    (%rcx,%rax,1), %r14 # r14 = &dst[i][0][0]
    leaq    (%rbx,%r15,1), %rbp # rbp = &src[i+1][0][0]
    addq    %rsi, %rbp          # rbp = &src[i+1][1][0]
    leaq    (%rbx,%rsi,1), %rax # rax = &src[i][1][0]
    movq    %rax, %r12
    subq    %rsi, %r12          # r12 = &src[i][0][0]
    leaq    (%rax,%rsi,1), %r13 # r13 = &src[i][2][0]
    subq    %r15, %rbx          # rbx = &src[i-1][0][0]
    addq    %rsi, %rbx          # rbx = &src[i-1][1][0]
    addq    %rsi, %r14          # r14 = &dst[i][1][0]
    movq    %r8, %r9            # j counter = n-2
.Lj:
    movq    $1, %r10
    cmpq    %r11, %r10
    jae     .Lscalar
.Lvec:
    vmovupd (%rax,%r10,8), %ymm4           # c
    vaddpd  %ymm4, %ymm4, %ymm5            # 2c
    vmovupd (%rbp,%r10,8), %ymm0           # A[i+1][j][k]
    vsubpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%rbx,%r10,8), %ymm0, %ymm0    # d_i
    vmovupd (%r13,%r10,8), %ymm1           # A[i][j+1][k]
    vsubpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%r12,%r10,8), %ymm1, %ymm1    # d_j
    vaddpd  %ymm1, %ymm0, %ymm2            # (d_i + d_j)
    vmovupd 8(%rax,%r10,8), %ymm3          # A[i][j][k+1]
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3  # d_k
    vaddpd  %ymm3, %ymm2, %ymm2            # (d_i + d_j) + d_k
    vmulpd  %ymm15, %ymm2, %ymm2           # 0.125 * sum
    vaddpd  %ymm4, %ymm2, %ymm2            # c + 0.125 * sum
    vmovupd %ymm2, (%r14,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lvec
.Lscalar:
    cmpq    %r8, %r10
    ja      .Llinedone             # scalar part runs k = 1 .. n-2 (<= r8)
.Lscl:
    vmovsd  (%rax,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm4, %xmm5
    vmovsd  (%rbp,%r10,8), %xmm0
    vsubsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%rbx,%r10,8), %xmm0, %xmm0    # d_i
    vmovsd  (%r13,%r10,8), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%r12,%r10,8), %xmm1, %xmm1    # d_j
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3  # d_k
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10,8)
    addq    $1, %r10
    cmpq    %r8, %r10
    jbe     .Lscl
.Llinedone:
    addq    %rsi, %rbx          # advance all six line pointers one row
    addq    %rsi, %rbp
    addq    %rsi, %rax
    addq    %rsi, %r12
    addq    %rsi, %r13
    addq    %rsi, %r14
    decq    %r9
    jnz     .Lj
    movq    (%rsp), %rax        # next i?
    cmpq    8(%rsp), %rax
    jbe     .Li
    xchgq   %rdx, %rcx          # swap source / destination
    decq    %rdi
    jnz     .Lhalf

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, . - heat3d

    .section .rodata
    .align  8
.LC0:
    .double 0.125

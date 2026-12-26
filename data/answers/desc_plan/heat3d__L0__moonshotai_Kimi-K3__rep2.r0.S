# heat3d: 7-point 3D heat stencil, A->B / B->A sweeps.
#
#   void heat3d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
#
# Element (i,j,k) of X is at X + 8*((i*n + j)*n + k).
# One sweep is run 2*tsteps times; the source/destination base
# registers are exchanged after every sweep.
#
# Register map (all 16 GPRs, no spills inside the k loop):
#   r15 = sweep counter (2*tsteps down to 0)
#   r14 = m = n-2 (interior extent per dimension)
#   r13 = destination array of current sweep (B first)
#   r12 = source array of current sweep (A first)
#   rbp = BP = 8*n*n   (plane stride in bytes)
#   rbx = BR = 8*n     (row stride in bytes)
#   rax = i counter      rcx = j counter
#   rdx = pRow = &src[(i*n+j)*n + 1]   (k = 1)
#   rsi = pDst = &dst[(i*n+j)*n + 1]
#   rdi = o, byte offset along the row (o = 8*(k-1))
#   r8  = pRow + BP    r9 = pRow - BP
#   r10 = pRow + BR    r11 = pRow - BR
# Stack slots (32 reserved bytes):
#   0(%rsp)  = oEndV = 8*(m & ~3)   (end of 4-wide vector part)
#   8(%rsp)  = oEnd  = 8*m          (end of interior part)
#   16(%rsp) = pI_src = &src[(i*n+1)*n + 1] for current i
#   24(%rsp) = pI_dst = same for dst
# Vector registers:
#   ymm14 = 0.125 broadcast, ymm15 = 2.0 broadcast
#   ymm0..ymm10 = temporaries

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    leaq    -2(%rsi), %r14          # m = n - 2
    testq   %r14, %r14
    jle     .Lexit                  # nothing to do if n <= 2
    leaq    (%rdi,%rdi), %r15       # sweep count = 2*tsteps
    testq   %r15, %r15
    jle     .Lexit                  # nothing to do if tsteps <= 0

    movq    %rdx, %r12              # src = A
    movq    %rcx, %r13              # dst = B
    leaq    0(,%rsi,8), %rbx        # BR = 8*n
    imulq   %rsi, %rsi              # n*n
    leaq    0(,%rsi,8), %rbp        # BP = 8*n*n
    leaq    0(,%r14,8), %rax
    movq    %rax, 8(%rsp)           # oEnd = 8*m
    movq    %r14, %rax
    andq    $-4, %rax               # m & ~3
    leaq    0(,%rax,8), %rax
    movq    %rax, 0(%rsp)           # oEndV = 8*(m & ~3)

    vbroadcastsd .LC_eighth(%rip), %ymm14
    vbroadcastsd .LC_two(%rip), %ymm15

# ---------------- sweep loop (runs exactly 2*tsteps times) ----------------
.Lsweep:
    # pI_src/pI_dst = base + BP + BR + 8  == element (1,1,1)
    leaq    (%r12,%rbp), %rax
    addq    %rbx, %rax
    addq    $8, %rax
    movq    %rax, 16(%rsp)
    leaq    (%r13,%rbp), %rax
    addq    %rbx, %rax
    addq    $8, %rax
    movq    %rax, 24(%rsp)
    movq    %r14, %rax              # i = m .. 1

.Li_loop:
    movq    16(%rsp), %rdx          # pRow = (i, 1, 1) of src
    movq    24(%rsp), %rsi          # pDst = (i, 1, 1) of dst
    movq    %r14, %rcx              # j = m .. 1

.Lj_loop:
    leaq    (%rdx,%rbp), %r8        # &(i+1, j, 1)
    movq    %rdx, %r9
    subq    %rbp, %r9               # &(i-1, j, 1)
    leaq    (%rdx,%rbx), %r10       # &(i, j+1, 1)
    movq    %rdx, %r11
    subq    %rbx, %r11              # &(i, j-1, 1)

    xorl    %edi, %edi              # o = 0 (k = 1)
    cmpq    0(%rsp), %rdi
    jae     .Lkvec_done             # skip vector part if oEndV == 0

# 4 doubles per iteration; FP order identical to the C expression
.Lkvec:
    vmovupd (%rdx,%rdi), %ymm0      # c   = src(i, j, k)
    vmovupd (%r8,%rdi), %ymm1       # ip  = src(i+1, j, k)
    vmovupd (%r9,%rdi), %ymm2       # im  = src(i-1, j, k)
    vmovupd (%r10,%rdi), %ymm3      # jp  = src(i, j+1, k)
    vmovupd (%r11,%rdi), %ymm4      # jm  = src(i, j-1, k)
    vmovupd 8(%rdx,%rdi), %ymm5     # kp  = src(i, j, k+1)
    vmovupd -8(%rdx,%rdi), %ymm6    # km  = src(i, j, k-1)
    vmulpd  %ymm15, %ymm0, %ymm7    # 2.0*c
    vsubpd  %ymm7, %ymm1, %ymm1     # ip - 2c
    vaddpd  %ymm2, %ymm1, %ymm1     #   + im
    vmulpd  %ymm14, %ymm1, %ymm8    # t1 = 0.125*(...)
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm9    # t2
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm10   # t3
    vaddpd  %ymm9, %ymm8, %ymm8     # t1 + t2
    vaddpd  %ymm10, %ymm8, %ymm8    #   + t3
    vaddpd  %ymm0, %ymm8, %ymm8     #   + c
    vmovupd %ymm8, (%rsi,%rdi)
    addq    $32, %rdi
    cmpq    0(%rsp), %rdi
    jb      .Lkvec
.Lkvec_done:

# scalar remainder (m mod 4 elements, or all of it when m < 4)
.Lkscal:
    cmpq    8(%rsp), %rdi
    jae     .Lk_done
    vmovsd  (%rdx,%rdi), %xmm0
    vmovsd  (%r8,%rdi), %xmm1
    vmovsd  (%r9,%rdi), %xmm2
    vmovsd  (%r10,%rdi), %xmm3
    vmovsd  (%r11,%rdi), %xmm4
    vmovsd  8(%rdx,%rdi), %xmm5
    vmovsd  -8(%rdx,%rdi), %xmm6
    vmulsd  %xmm15, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm8
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm9
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    vaddsd  %xmm0, %xmm8, %xmm8
    vmovsd  %xmm8, (%rsi,%rdi)
    addq    $8, %rdi
    jmp     .Lkscal
.Lk_done:

    addq    %rbx, %rdx              # next j row
    addq    %rbx, %rsi
    decq    %rcx
    jnz     .Lj_loop

    addq    %rbp, 16(%rsp)          # next i plane
    addq    %rbp, 24(%rsp)
    decq    %rax
    jnz     .Li_loop

    xchgq   %r12, %r13              # swap source and destination
    decq    %r15
    jnz     .Lsweep

.Lexit:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_eighth:
    .quad   0x3FC0000000000000      # 0.125
.LC_two:
    .quad   0x4000000000000000      # 2.0

    .section .note.GNU-stack,"",@progbits

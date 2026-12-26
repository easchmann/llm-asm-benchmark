# heat3d.S -- 7-point 3D heat stencil, two sweeps per timestep.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
#
# Strategy: one generic "pass" computes dst <- stencil(src); run 2*tsteps
# passes, swapping src/dst (and negating the dst-src delta) after each.
# Since 2*tsteps is even, the final state lands in A and B holds the
# next-to-last state -- exactly the final memory contents of the C loop
# nest. A and B do not overlap, and only src is ever read, so this is safe.
# Only interior elements (1 <= i,j,k <= n-2) are stored; boundaries are
# never written. Loads stay inside the arrays (indices 0 .. n-1).

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12              # r12 = src base (A on first pass)
    mov     %rcx, %r13              # r13 = dst base (B on first pass)
    lea     (%rdi,%rdi), %r14       # r14 = 2*tsteps passes to run
    mov     %rsi, %rax
    imul    %rsi, %rax              # rax = n*n
    lea     0(,%rax,8), %rbp        # rbp = Si = 8*n*n   (i-plane stride, bytes)
    lea     0(,%rsi,8), %rbx        # rbx = Sj = 8*n     (j-row   stride, bytes)
    mov     %rbx, %r10
    neg     %r10                    # r10 = -Sj
    mov     %rbp, %r11
    neg     %r11                    # r11 = -Si
    lea     -2(%rsi), %r15          # r15 = m = n-2      (interior extent)
    mov     %r13, %r9
    sub     %r12, %r9               # r9  = dst - src    (store delta)

    vbroadcastsd .LCeighth(%rip), %ymm15   # 0.125 in all four lanes

# ---------------------------------------------------------------------------
# One pass: dst(i,j,k) = 0.125*((ip-2c+im) + (jp-2c+jm) + (kp-2c+km)) + c
# ---------------------------------------------------------------------------
.Lpass:
    lea     (%r12,%rbp), %rsi       # rsi = src plane pointer, i = 1
    mov     %r15, %r8               # i counter = m  (i = 1 .. n-2)
.Li:
    lea     (%rsi,%rbx), %rax       # rax = src row pointer, j = 1
    mov     %r15, %rdx              # j counter = m  (j = 1 .. n-2)
.Lj:
    lea     8(%rax), %rcx           # p = &src(i,j,1)
    mov     %r15, %rdi
    shr     $2, %rdi                # vector iterations = m/4
    test    %rdi, %rdi
    jz      .Ltail_setup

    .p2align 4
.Lkvec:                             # 4 doubles per iteration
    vmovupd (%rcx), %ymm0           # c  = src(i,j,k)
    vaddpd  %ymm0, %ymm0, %ymm1     # 2*c

    vmovupd (%rcx,%rbp), %ymm2      # src(i+1,j,k)
    vsubpd  %ymm1, %ymm2, %ymm2     #   -2c
    vmovupd (%rcx,%r11), %ymm3      # src(i-1,j,k)
    vaddpd  %ymm3, %ymm2, %ymm2     # vi = ip - 2c + im

    vmovupd (%rcx,%rbx), %ymm4      # src(i,j+1,k)
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd (%rcx,%r10), %ymm5      # src(i,j-1,k)
    vaddpd  %ymm5, %ymm4, %ymm4     # vj = jp - 2c + jm

    vmovupd 8(%rcx), %ymm6          # src(i,j,k+1)
    vsubpd  %ymm1, %ymm6, %ymm6
    vmovupd -8(%rcx), %ymm7         # src(i,j,k-1)
    vaddpd  %ymm7, %ymm6, %ymm6     # vk = kp - 2c + km

    vaddpd  %ymm4, %ymm2, %ymm2     # vi + vj
    vaddpd  %ymm6, %ymm2, %ymm2     #      + vk
    vmulpd  %ymm15, %ymm2, %ymm2    #      * 0.125
    vaddpd  %ymm0, %ymm2, %ymm2     #      + c
    vmovupd %ymm2, (%rcx,%r9)       # dst(i,j,k..k+3)

    add     $32, %rcx
    dec     %rdi
    jnz     .Lkvec

.Ltail_setup:
    mov     %r15, %rdi
    and     $3, %rdi                # leftover elements = m%4 (0..3)
    test    %rdi, %rdi
    jz      .Lrow_done
.Lkscalar:                          # 1 double per iteration, same math
    vmovsd  (%rcx), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rcx,%rbp), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rcx,%r11), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  (%rcx,%rbx), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vmovsd  (%rcx,%r10), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  8(%rcx), %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vmovsd  -8(%rcx), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2    # low lane of ymm15 is 0.125
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9)

    add     $8, %rcx
    dec     %rdi
    jnz     .Lkscalar

.Lrow_done:
    add     %rbx, %rax              # next row (j++)
    dec     %rdx
    jnz     .Lj
    add     %rbp, %rsi              # next plane (i++)
    dec     %r8
    jnz     .Li

    xchg    %r12, %r13              # swap src <-> dst
    neg     %r9                     # store delta flips sign
    dec     %r14
    jnz     .Lpass

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LCeighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits

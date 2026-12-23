# heat3d.S
#
# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step = two passes over the interior:
#   pass 1: B <- stencil(A)   (source = A, dest = B)
#   pass 2: A <- stencil(B)   (source = B, dest = A)
# so the code runs exactly 2*tsteps passes, swapping source/dest each pass.
#
# stencil: out = c + 0.125 * (sum_of_6_neighbors - 6*c)
#
# Register map (durable):
#   r15 = pass countdown (2*tsteps)
#   r12 = 8*n*n   (i stride, bytes)
#   r13 = 8*n     (j stride, bytes)
#   r14 = -8*n*n
#   rsi = -8*n    (n is dead once strides are built)
#   rbp = m = n-2 (interior extent per dimension)
#   rdx = current source base, rcx = current dest base (xchg'd per pass)
#   ymm15 = broadcast(0.125), ymm14 = broadcast(6.0)
# Loop/scratch:
#   r10 = i countdown, r8 = i-plane byte offset (8*i*n*n)
#   r11 = j countdown, r9 = row byte offset (8*i*n*n + 8*j*n)
#   rax = running source ptr (element (i,j,k)), rbx = running dest ptr
#   rdi = k-loop counter (tsteps dead by then)
#   ymm0-ymm4 / xmm0-xmm4 = vector/scalar scratch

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

    # ---- derived strides and counters (before clobbering args) ----
    movq    %rsi, %rax
    imulq   %rsi, %rax              # rax = n*n
    leaq    0(,%rax,8), %r12        # r12 = 8*n*n
    movq    %r12, %r14
    negq    %r14                    # r14 = -8*n*n
    leaq    0(,%rsi,8), %r13        # r13 = 8*n
    leaq    -2(%rsi), %rbp          # rbp = m = n-2
    movq    %r13, %rsi
    negq    %rsi                    # rsi = -8*n
    leaq    (%rdi,%rdi), %r15       # r15 = 2*tsteps

    testq   %r15, %r15
    je      .Ldone                  # safety no-op if tsteps == 0

    vbroadcastsd .LC125(%rip), %ymm15   # 0.125 in all lanes
    vbroadcastsd .LC6(%rip), %ymm14     # 6.0   in all lanes

    # rdx = source, rcx = destination for this pass
.Lpass_loop:
    testq   %rbp, %rbp
    jle     .Lpass_next             # degenerate interior: nothing to write

    movq    %rbp, %r10              # i countdown = m  (i = 1 .. n-2)
    movq    %r12, %r8               # plane offset for i = 1: 8*1*n*n
.Li_loop:
    movq    %rbp, %r11              # j countdown = m  (j = 1 .. n-2)
    leaq    (%r8,%r13), %r9         # row offset for j = 1
.Lj_loop:
    leaq    8(%rdx,%r9), %rax       # pSrc = &src(i,j,1)
    leaq    8(%rcx,%r9), %rbx       # pDst = &dst(i,j,1)

    # ---- vector k loop: 4 doubles per iteration, count = m>>2 ----
    movq    %rbp, %rdi
    shrq    $2, %rdi
    testq   %rdi, %rdi
    je      .Ltail_setup
.Lkvec_loop:
    vmovupd -8(%rax), %ymm0         # src(i,j,k-1)
    vaddpd  8(%rax), %ymm0, %ymm0   # + src(i,j,k+1)
    vmovupd (%rax,%rsi), %ymm1      # src(i,j-1,k)
    vaddpd  (%rax,%r13), %ymm1, %ymm1   # + src(i,j+1,k)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r14), %ymm2      # src(i-1,j,k)
    vaddpd  (%rax,%r12), %ymm2, %ymm2   # + src(i+1,j,k)
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 = sum of 6 neighbors
    vmovupd (%rax), %ymm3           # ymm3 = center
    vmulpd  %ymm14, %ymm3, %ymm4    # 6*center
    vsubpd  %ymm4, %ymm0, %ymm0     # lap = sumN - 6*center
    vmulpd  %ymm15, %ymm0, %ymm0    # 0.125*lap
    vaddpd  %ymm3, %ymm0, %ymm0     # center + 0.125*lap
    vmovupd %ymm0, (%rbx)
    addq    $32, %rax
    addq    $32, %rbx
    decq    %rdi
    jne     .Lkvec_loop

    # ---- scalar tail: remaining m&3 elements ----
.Ltail_setup:
    movq    %rbp, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    je      .Lrow_done
.Lktail_loop:
    vmovsd  -8(%rax), %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vmovsd  (%rax,%rsi), %xmm1
    vaddsd  (%rax,%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r14), %xmm2
    vaddsd  (%rax,%r12), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # sum of 6 neighbors
    vmovsd  (%rax), %xmm3           # center
    vmulsd  %xmm14, %xmm3, %xmm4    # 6*center
    vsubsd  %xmm4, %xmm0, %xmm0     # lap
    vmulsd  %xmm15, %xmm0, %xmm0    # 0.125*lap
    vaddsd  %xmm3, %xmm0, %xmm0     # center + 0.125*lap
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rax
    addq    $8, %rbx
    decq    %rdi
    jne     .Lktail_loop

.Lrow_done:
    addq    %r13, %r9               # j += 1
    decq    %r11
    jne     .Lj_loop
    addq    %r12, %r8               # i += 1
    decq    %r10
    jne     .Li_loop

.Lpass_next:
    xchgq   %rdx, %rcx              # swap source/destination
    decq    %r15
    jne     .Lpass_loop

.Ldone:
    vzeroupper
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
.LC125:
    .double 0.125
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits

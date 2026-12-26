# heat3d - explicit 3D heat equation stencil, two half-steps per time step.
# void heat3d(long tsteps, long n, double *A, double *B)
# Element (i,j,k) is at offset (i*n + j)*n + k.
# Each half-step: dst = 0.25*src_center + 0.125*(6 neighbors of src), interior only.
# AVX2 vectorized over k (4 doubles per iteration), scalar remainder.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $64, %rsp

    # Register map:
    #   rbx : remaining half-step counter (2*tsteps)
    #   rbp : n
    #   r12 : current source base (A), r13 : current destination base (B)
    #   r14 : i loop counter, r15 : j loop counter
    #   rcx : 8*n*n (byte offset between planes), rdx : 8*n (byte row stride)
    #   r10 : src center row, r11 : dst center row
    #   r8  : src row (i+1), r9 : src row (i-1), rsi : src row (j+1), rdi : src row (j-1)
    #   rax : k loop counter
    #   ymm6 : 0.25, ymm7 : 0.125 ; ymm0-2 : temporaries

    mov  %rsi, %rbp            # n
    lea  (%rdi,%rdi), %rbx     # 2*tsteps half-steps
    mov  %rdx, %r12            # source = A
    mov  %rcx, %r13            # destination = B

    # rcx = 8*n*n
    mov  %rsi, %rcx
    imul %rsi, %rcx
    shl  $3, %rcx
    # rdx = 8*n
    mov  %rbp, %rdx
    shl  $3, %rdx
    # iend = n-2 (used for i, j, and scalar-k bounds)
    lea  -2(%rbp), %rax
    mov  %rax, 16(%rsp)
    # kvend = n-5 (last k for full 4-wide vector iterations, k+3 <= n-2)
    lea  -5(%rbp), %rax
    mov  %rax, 24(%rsp)
    # build 0.25 in ymm6
    movabsq $0x3FD0000000000000, %rax
    movq %rax, 32(%rsp)
    movq %rax, 40(%rsp)
    movq %rax, 48(%rsp)
    movq %rax, 56(%rsp)
    vmovups 32(%rsp), %ymm6
    # build 0.125 in ymm7
    movabsq $0x3FC0000000000000, %rax
    movq %rax, 32(%rsp)
    movq %rax, 40(%rsp)
    movq %rax, 48(%rsp)
    movq %rax, 56(%rsp)
    vmovups 32(%rsp), %ymm7

.Lstep:
    # ---------------- one sweep: r12 (src) -> r13 (dst) ----------------
    mov  $1, %r14              # i = 1
.Li:
    cmpq 16(%rsp), %r14        # i > n-2 ?
    jg   .Liend

    mov  $1, %r15              # j = 1
.Lj:
    cmpq 16(%rsp), %r15        # j > n-2 ?
    jg   .Ljend

    # row center pointers: (i*n + j)*n elements from base
    mov  %r14, %rax
    imul %rbp, %rax
    add  %r15, %rax
    imul %rbp, %rax
    lea  (%r12,%rax,8), %r10   # src row center
    lea  (%r13,%rax,8), %r11   # dst row center
    mov  %r10, %r8
    add  %rcx, %r8             # src row (i+1,j)
    mov  %r10, %r9
    sub  %rcx, %r9             # src row (i-1,j)
    mov  %r10, %rsi
    add  %rdx, %rsi            # src row (i,j+1)
    mov  %r10, %rdi
    sub  %rdx, %rdi            # src row (i,j-1)

    mov  $1, %rax              # k = 1
.Lkvec:
    cmpq 24(%rsp), %rax        # k > n-5 ?
    jg   .Lkvecend
    # ymm1 = sum of 6 neighbors
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd (%rsi,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd -8(%r10,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd 8(%r10,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    # result = 0.125*sum + 0.25*center
    vmovupd (%r10,%rax,8), %ymm0
    vmulpd %ymm6, %ymm0, %ymm0
    vmulpd %ymm7, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    add  $4, %rax
    jmp  .Lkvec
.Lkvecend:
.Lksc:
    cmpq 16(%rsp), %rax        # k > n-2 ?
    jg   .Lkscend
    vmovsd (%r9,%rax,8), %xmm1
    vaddsd (%r8,%rax,8), %xmm1, %xmm1
    vaddsd (%rdi,%rax,8), %xmm1, %xmm1
    vaddsd (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd 8(%r10,%rax,8), %xmm1, %xmm1
    vaddsd -8(%r10,%rax,8), %xmm1, %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vmovsd (%r10,%rax,8), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rax,8)
    inc  %rax
    jmp  .Lksc
.Lkscend:
    inc  %r15
    jmp  .Lj
.Ljend:
    inc  %r14
    jmp  .Li
.Liend:
    # ---------------- end of sweep ----------------
    xchg %r12, %r13            # swap source and destination for next half-step
    dec  %rbx
    jnz  .Lstep

    vzeroupper
    add  $64, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size heat3d, .-heat3d

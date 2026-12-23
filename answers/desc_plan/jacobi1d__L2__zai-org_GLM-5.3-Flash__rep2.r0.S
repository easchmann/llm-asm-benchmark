# jacobi1d -- 3-point Jacobi stencil, tsteps iterations
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Each timestep:
#   B_i = (A_{i-1} + A_i + A_{i+1}) / 3   for 1 <= i <= n-2
#   A_i = (B_{i-1} + B_i + B_{i+1}) / 3   for 1 <= i <= n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# GNU as, AT&T syntax, x86-64 System V. Uses AVX (256-bit) only.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rdi, %rbx                  # rbx = tsteps countdown
    mov     %rsi, %r14                  # r14 = n
    mov     %rdx, %r12                  # r12 = base of A
    mov     %rcx, %r13                  # r13 = base of B

    # ymm0 = broadcast 3.0 for vector divisions
    vbroadcastsd .Lthree(%rip), %ymm0

.Ltimestep:
    # ---------------------------------------------------------------
    # Pass 1: B_i = (A_{i-1} + A_i + A_{i+1}) / 3,  i = 1 .. n-2
    # ---------------------------------------------------------------
    mov     %r14, %rax
    sub     $2, %rax                    # rax = m = n-2 (interior count)
    mov     %rax, %rcx
    shr     $2, %rcx                    # rcx = nv = m / 4 full vectors

    lea     0(%r12), %r10               # A_{i-1} lane base (elements 4k+0..)
    lea     8(%r12), %r11               # A_i     lane base (elements 4k+1..)
    lea     16(%r12), %r8               # A_{i+1} lane base (elements 4k+2..)
    lea     8(%r13), %r9                # B_i     store base (elements 4k+1..)
    jrcxz   .Lp1tail

.Lp1vec:
    vmovupd (%r10), %ymm1               # A_{i-1} block
    vmovupd (%r11), %ymm2               # A_i     block
    vmovupd (%r8),  %ymm3               # A_{i+1} block
    vaddpd  %ymm2, %ymm1, %ymm1         # A_{i-1} + A_i
    vaddpd  %ymm3, %ymm1, %ymm1         # + A_{i+1}
    vdivpd  %ymm0, %ymm1, %ymm1         # / 3.0
    vmovupd %ymm1, (%r9)                # store B_i block
    add     $32, %r10
    add     $32, %r11
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lp1vec

.Lp1tail:
    # scalar tail: r = m & 3 remaining interior elements
    # (r10/r11/r8/r9 already point at i = 4*nv+1 after the vector loop,
    #  and are still correct even when nv == 0)
    mov     %rax, %rdx                  # rax (m) preserved across vector loop
    and     $3, %rdx
    jz      .Lpass2

.Lp1stail:
    movsd   (%r10), %xmm1               # A_{i-1}
    movsd   (%r11), %xmm2               # A_i
    movsd   (%r8),  %xmm3               # A_{i+1}
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    divsd   .Lthree(%rip), %xmm1        # / 3.0
    movsd   %xmm1, (%r9)                # B_i
    add     $8, %r10
    add     $8, %r11
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .Lp1stail

    # ---------------------------------------------------------------
    # Pass 2: A_i = (B_{i-1} + B_i + B_{i+1}) / 3,  i = 1 .. n-2
    # ---------------------------------------------------------------
.Lpass2:
    mov     %r14, %rax
    sub     $2, %rax                    # rax = m = n-2
    mov     %rax, %rcx
    shr     $2, %rcx                    # rcx = nv

    lea     0(%r13), %r10               # B_{i-1} lane base
    lea     8(%r13), %r11               # B_i     lane base
    lea     16(%r13), %r8               # B_{i+1} lane base
    lea     8(%r12), %r9                # A_i     store base
    jrcxz   .Lp2tail

.Lp2vec:
    vmovupd (%r10), %ymm1               # B_{i-1} block
    vmovupd (%r11), %ymm2               # B_i     block
    vmovupd (%r8),  %ymm3               # B_{i+1} block
    vaddpd  %ymm2, %ymm1, %ymm1         # B_{i-1} + B_i
    vaddpd  %ymm3, %ymm1, %ymm1         # + B_{i+1}
    vdivpd  %ymm0, %ymm1, %ymm1         # / 3.0
    vmovupd %ymm1, (%r9)                # store A_i block
    add     $32, %r10
    add     $32, %r11
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lp2vec

.Lp2tail:
    mov     %rax, %rdx
    and     $3, %rdx
    jz      .Lendstep

.Lp2stail:
    movsd   (%r10), %xmm1               # B_{i-1}
    movsd   (%r11), %xmm2               # B_i
    movsd   (%r8),  %xmm3               # B_{i+1}
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    divsd   .Lthree(%rip), %xmm1        # / 3.0
    movsd   %xmm1, (%r9)                # A_i
    add     $8, %r10
    add     $8, %r11
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .Lp2stail

.Lendstep:
    dec     %rbx
    jnz     .Ltimestep

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  32
.Lthree:
    .double 3.0

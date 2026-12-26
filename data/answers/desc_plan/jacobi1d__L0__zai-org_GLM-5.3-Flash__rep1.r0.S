# jacobi1d - 3-point stencil, t timesteps, two passes per timestep:
#   B[1..n-2] = (A[i-1]+A[i]+A[i+1]) / 3.0
#   A[1..n-2] = (B[i-1]+B[i]+B[i+1]) / 3.0
#
# System V x86-64: tsteps=rdi, n=rsi, A=rdx, B=rcx. Returns nothing.
# AVX (256-bit) used for the vector part; scalar tail uses VEX-encoding SSE.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # ---------------------------------------------------------------
    # Register assignment:
    #   r10 = remaining timesteps
    #   r9  = m  = n - 2          (number of interior outputs)
    #   r12 = nv = m >> 2         (full vector iterations per pass)
    #   r13 = rem = m & 3         (scalar tail length, 0..3)
    #   rbx = current source base, rbp = current destination base
    #         (xchg'd between the two passes of each timestep)
    #   r14 = vector loop counter, r15 = scalar loop counter
    #   rax = vector element index i0 (1 + 4k)
    #   r11 = scalar element index i
    #   rcx = inner pass counter (2 per timestep)
    #   rdi = scratch
    #   ymm4/xmm3 = constant 3.0
    # ---------------------------------------------------------------
    mov  %rdi, %r10                 # tsteps
    mov  %rdx, %rbx                 # A  (source of pass 1)
    mov  %rcx, %rbp                 # B  (destination of pass 1)

    lea  -2(%rsi), %r9              # m = n - 2
    mov  %r9, %r12
    shr  $2, %r12                   # nv = floor(m / 4)
    mov  %r9, %r13
    andq $3, %r13                   # rem = m & 3

    lea  THREE_VEC(%rip), %rdi
    vmovupd (%rdi), %ymm4           # 4 x 3.0
    vmovsd  (%rdi), %xmm3           # scalar 3.0 (low 8 bytes)

    # Defensive early-out (guaranteed not to trigger, but the loops
    # below are do-while so make them safe anyway).
    cmpq $0, %r9
    jle  .Ldone
    cmpq $0, %r10
    jle  .Ldone

    # ---------------------------------------------------------------
    # Timestep loop
    # ---------------------------------------------------------------
.Ltimestep:
    mov  $2, %ecx                   # two passes per timestep
.Lpass:
    # ---------------- vector loop: i0 = 1, 5, 9, ... ----------------
    test %r12, %r12
    jz   .Lscalar
    mov  %r12, %r14
    mov  $1, %rax                   # i0 = 1
.Lvec:
    vmovupd -8(%rbx,%rax,8), %ymm0  # src[i0-1 .. i0+2]
    vmovupd  0(%rbx,%rax,8), %ymm1  # src[i0   .. i0+3]
    vmovupd  8(%rbx,%rax,8), %ymm2  # src[i0+1 .. i0+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0     # true divide by 3.0 (bit-exact)
    vmovupd %ymm0, 0(%rbp,%rax,8)   # dst[i0 .. i0+3]
    add  $4, %rax
    dec  %r14
    jnz  .Lvec

    # ---------------- scalar tail: i = 4*nv+1 .. n-2 ----------------
.Lscalar:
    test %r13, %r13
    jz   .Lswap
    mov  %r13, %r15
    lea  1(,%r12,4), %r11           # i = 4*nv + 1
.Lsc:
    vmovsd -8(%rbx,%r11,8), %xmm0   # src[i-1]
    vaddsd 0(%rbx,%r11,8), %xmm0, %xmm0   # + src[i]
    vaddsd 8(%rbx,%r11,8), %xmm0, %xmm0   # + src[i+1]
    vdivsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, 0(%rbp,%r11,8)    # dst[i]
    inc  %r11
    dec  %r15
    jnz  .Lsc

.Lswap:
    xchg %rbx, %rbp                 # swap source/destination roles
    dec  %ecx
    jnz  .Lpass

    dec  %r10
    jnz  .Ltimestep

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
THREE_VEC:
    .double 3.0, 3.0, 3.0, 3.0

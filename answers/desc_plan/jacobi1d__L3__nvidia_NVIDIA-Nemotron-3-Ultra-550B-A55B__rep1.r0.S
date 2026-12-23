.section .rodata
.align 8
one_third:
    .double 0.33333333333333331483

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Load constant 1/3 into YMM0 (broadcast to all 4 lanes)
    vbroadcastsd one_third(%rip), %ymm0

    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    # Compute N = n - 2 (number of interior elements) -> R12
    movq    %rsi, %r12
    subq    $2, %r12

    # Compute max_i_vec = n - 5 (last i that starts a full 4-element vector chunk) -> R13
    movq    %rsi, %r13
    subq    $5, %r13

    # Outer loop counter (tsteps) -> RBX
    movq    %rdi, %rbx

outer_loop:
    # ============================================================
    # Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
    # Source base = RDX (A), Dest base = RCX (B)
    # ============================================================
    movq    $1, %rax                # i = 1
    cmpq    %r13, %rax
    jg      .Lvec1_end              # skip vector loop if max_i_vec < 1

.Lvec1_loop:
    vmovupd -8(%rdx,%rax,8), %ymm1  # A[i-1 .. i+2]
    vmovupd  0(%rdx,%rax,8), %ymm2  # A[i   .. i+3]
    vmovupd  8(%rdx,%rax,8), %ymm3  # A[i+1 .. i+4]
    vaddpd   %ymm2, %ymm1, %ymm4    # ymm4 = ymm1 + ymm2
    vaddpd   %ymm3, %ymm4, %ymm4    # ymm4 += ymm3
    vmulpd   %ymm0, %ymm4, %ymm4    # ymm4 *= 1/3
    vmovupd  %ymm4, 0(%rcx,%rax,8)  # store to B[i .. i+3]
    addq     $4, %rax               # i += 4
    cmpq     %r13, %rax
    jle      .Lvec1_loop

.Lvec1_end:
    # Scalar remainder loop for sweep 1
    cmpq    %r12, %rax
    jg      .Lsca1_end

.Lsca1_loop:
    vmovsd  -8(%rdx,%rax,8), %xmm1  # A[i-1]
    vaddsd   0(%rdx,%rax,8), %xmm1, %xmm1  # + A[i]
    vaddsd   8(%rdx,%rax,8), %xmm1, %xmm1  # + A[i+1]
    vmulsd   %xmm0, %xmm1, %xmm1    # * 1/3 (xmm0 = low 64 bits of ymm0)
    vmovsd   %xmm1, 0(%rcx,%rax,8)  # store to B[i]
    incq     %rax
    cmpq     %r12, %rax
    jle      .Lsca1_loop

.Lsca1_end:

    # ============================================================
    # Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
    # Source base = RCX (B), Dest base = RDX (A)
    # ============================================================
    movq    $1, %rax                # i = 1
    cmpq    %r13, %rax
    jg      .Lvec2_end

.Lvec2_loop:
    vmovupd -8(%rcx,%rax,8), %ymm1  # B[i-1 .. i+2]
    vmovupd  0(%rcx,%rax,8), %ymm2  # B[i   .. i+3]
    vmovupd  8(%rcx,%rax,8), %ymm3  # B[i+1 .. i+4]
    vaddpd   %ymm2, %ymm1, %ymm4
    vaddpd   %ymm3, %ymm4, %ymm4
    vmulpd   %ymm0, %ymm4, %ymm4
    vmovupd  %ymm4, 0(%rdx,%rax,8)  # store to A[i .. i+3]
    addq     $4, %rax
    cmpq     %r13, %rax
    jle      .Lvec2_loop

.Lvec2_end:
    # Scalar remainder loop for sweep 2
    cmpq    %r12, %rax
    jg      .Lsca2_end

.Lsca2_loop:
    vmovsd  -8(%rcx,%rax,8), %xmm1  # B[i-1]
    vaddsd   0(%rcx,%rax,8), %xmm1, %xmm1  # + B[i]
    vaddsd   8(%rcx,%rax,8), %xmm1, %xmm1  # + B[i+1]
    vmulsd   %xmm0, %xmm1, %xmm1    # * 1/3
    vmovsd   %xmm1, 0(%rdx,%rax,8)  # store to A[i]
    incq     %rax
    cmpq     %r12, %rax
    jle      .Lsca2_loop

.Lsca2_end:

    # End of one time step
    decq    %rbx
    jnz     outer_loop

    # Epilogue: restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

.size jacobi1d, .-jacobi1d

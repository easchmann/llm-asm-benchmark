.section .rodata
.align 8
one_third:
    .double 0.33333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %rbp          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Precompute n-5 for vector loop limit
    movq    %rbp, %r14
    subq    $5, %r14            # r14 = n-5

    # Broadcast 1/3 to ymm15
    vbroadcastsd one_third(%rip), %ymm15

    # Check tsteps (guaranteed >=1, but keep loop structure)
    testq   %rbx, %rbx
    jle     .Lend_tsteps

.Ltsteps_loop:
    # ---------- Update B from A ----------
    # Vectorized part: process 4 elements per iteration
    movq    $1, %rax            # base index (i)
    jmp     .Lvec_B_check
.Lvec_B_loop:
    # Load three overlapping vectors from A: A[base-1..base+2], A[base..base+3], A[base+1..base+4]
    vmovupd -8(%r12,%rax,8), %ymm0        # A[base-1 .. base+2]
    vmovupd (%r12,%rax,8), %ymm1          # A[base .. base+3]
    vmovupd 8(%r12,%rax,8), %ymm2         # A[base+1 .. base+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)          # store to B[base .. base+3]

    addq    $4, %rax
.Lvec_B_check:
    cmpq    %r14, %rax
    jle     .Lvec_B_loop

    # Scalar tail for B
    movq    %rbp, %r15
    subq    $2, %r15            # r15 = n-2
    cmpq    %r15, %rax
    jg      .Ldone_B_scalar
.Lscalar_B_loop:
    vmovsd  -8(%r12,%rax,8), %xmm0   # A[i-1]
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r12,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0     # xmm15 low 64 bits = 1/3
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    cmpq    %r15, %rax
    jle     .Lscalar_B_loop

.Ldone_B_scalar:
    # ---------- Update A from B ----------
    movq    $1, %rax
    jmp     .Lvec_A_check
.Lvec_A_loop:
    # Load three overlapping vectors from B: B[base-1..base+2], B[base..base+3], B[base+1..base+4]
    vmovupd -8(%r13,%rax,8), %ymm0        # B[base-1 .. base+2]
    vmovupd (%r13,%rax,8), %ymm1          # B[base .. base+3]
    vmovupd 8(%r13,%rax,8), %ymm2         # B[base+1 .. base+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)          # store to A[base .. base+3]

    addq    $4, %rax
.Lvec_A_check:
    cmpq    %r14, %rax
    jle     .Lvec_A_loop

    # Scalar tail for A
    movq    %rbp, %r15
    subq    $2, %r15            # r15 = n-2
    cmpq    %r15, %rax
    jg      .Ldone_A_scalar
.Lscalar_A_loop:
    vmovsd  -8(%r13,%rax,8), %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)
    addq    $1, %rax
    cmpq    %r15, %rax
    jle     .Lscalar_A_loop

.Ldone_A_scalar:
    decq    %rbx
    jne     .Ltsteps_loop

.Lend_tsteps:
    vzeroupper                  # Avoid AVX-SSE transition penalty

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d

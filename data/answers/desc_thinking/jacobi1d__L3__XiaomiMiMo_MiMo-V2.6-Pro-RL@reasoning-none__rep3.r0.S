    .section .rodata
.Lconst_quarter:
    .double 0.25
.Lconst_half:
    .double 0.5

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r15          # tsteps
    movq %rsi, %r14          # n
    movq %rdx, %rbx          # A pointer
    movq %rcx, %r12          # B pointer
    leaq -1(%rsi), %r13     # r13 = n-1

    # Broadcast constants to all lanes
    vbroadcastsd .Lconst_quarter(%rip), %ymm15  # 0.25
    vbroadcastsd .Lconst_half(%rip), %ymm14     # 0.5

.Ltloop:
    testq %r15, %r15
    jz .Ldone

    # ===== Update B[i] for i = 1 .. n-2  using A[] =====
    # B[i] = 0.25*(A[i-1]+A[i+1]) + 0.5*A[i]
    movq $1, %r8

.Lbvec:
    movq %r8, %rax
    addq $4, %rax
    cmpq %r13, %rax           # i+4 <= n-1  => can process 4 elements
    jle .Lbvec_body
    jmp .Lbscalar

.Lbvec_body:
    # ymm1 = A[i-1..i+2]
    vmovupd -8(%rbx, %r8, 8), %ymm1
    # ymm2 = A[i..i+3]
    vmovupd (%rbx, %r8, 8), %ymm2
    # ymm3 = A[i+1..i+4]
    vmovupd 8(%rbx, %r8, 8), %ymm3

    # For j=0..3: B[i+j] = 0.25*(A[i+j-1]+A[i+j+1]) + 0.5*A[i+j]
    # (ymm1[j] + ymm3[j]) gives A[i+j-1]+A[i+j+1]
    vaddpd %ymm3, %ymm1, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4      # 0.25*(...)
    vmulpd %ymm14, %ymm2, %ymm2      # 0.5*A[i+j]
    vaddpd %ymm2, %ymm4, %ymm4       # B[i..i+3]

    vmovupd %ymm4, (%r12, %r8, 8)    # store B[i..i+3]

    addq $4, %r8
    cmpq %r13, %r8
    jl .Lbvec

.Lbscalar:
    cmpq %r13, %r8
    jge .Lb_done

.Lbscalar_loop:
    vmovsd -8(%rbx, %r8, 8), %xmm1   # A[i-1]
    vmovsd 8(%rbx, %r8, 8), %xmm2    # A[i+1]
    vaddsd %xmm2, %xmm1, %xmm3
    vmovsd (%rbx, %r8, 8), %xmm4     # A[i]
    vmulsd .Lconst_quarter(%rip), %xmm3, %xmm3
    vmulsd .Lconst_half(%rip), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r12, %r8, 8)    # store B[i]

    incq %r8
    cmpq %r13, %r8
    jl .Lbscalar_loop

.Lb_done:

    # ===== Update A[i] for i = 1 .. n-2  using B[] =====
    # A[i] = 0.25*(B[i-1]+B[i+1]) + 0.5*B[i]
    movq $1, %r8

.Lavec:
    movq %r8, %rax
    addq $4, %rax
    cmpq %r13, %rax
    jle .Lavec_body
    jmp .Lascalar

.Lavec_body:
    vmovupd -8(%r12, %r8, 8), %ymm1
    vmovupd (%r12, %r8, 8), %ymm2
    vmovupd 8(%r12, %r8, 8), %ymm3

    vaddpd %ymm3, %ymm1, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vmulpd %ymm14, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4

    vmovupd %ymm4, (%rbx, %r8, 8)   # store A[i..i+3]

    addq $4, %r8
    cmpq %r13, %r8
    jl .Lavec

.Lascalar:
    cmpq %r13, %r8
    jge .La_done

.Lascalar_loop:
    vmovsd -8(%r12, %r8, 8), %xmm1
    vmovsd 8(%r12, %r8, 8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm3
    vmovsd (%r12, %r8, 8), %xmm4
    vmulsd .Lconst_quarter(%rip), %xmm3, %xmm3
    vmulsd .Lconst_half(%rip), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx, %r8, 8)   # store A[i]

    incq %r8
    cmpq %r13, %r8
    jl .Lascalar_loop

.La_done:

    decq %r15
    jmp .Ltloop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size jacobi1d, .-jacobi1d

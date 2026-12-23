### heat3d.S
    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                 # align stack

    movq    %rsi, %r12               # r12 = n
    movq    %rdx, %r13               # r13 = A
    movq    %rcx, %r14               # r14 = B
    movq    %rdi, %r15               # r15 = tsteps

    # Constants
    vmovsd  .L_125(%rip), %xmm14     # 0.125
    vbroadcastsd %xmm14, %ymm14
    vmovsd  .L_2(%rip), %xmm15       # 2.0
    vbroadcastsd %xmm15, %ymm15

    # t loop
.Lt_loop:
    cmpq    $0, %r15
    je      .Ldone
    # A -> B update
    movq    $1, %r8                  # i = 1
    cmpq    $2, %r12
    jle     .Lskip_B
.Li_loop_B:
    movq    $1, %r9                  # j = 1
.Lj_loop_B:
    # compute offsets
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax               # base = (i*n + j)*n

    movq    $1, %r10                 # k = 1
    # for unrolled vector loop: process 4 columns at a time
    movq    %r12, %r11
    subq    $2, %r11                 # n-2
    leaq    (%rax,%r10), %rcx        # index into B for current (i,j,k)
    leaq    -1(%rax,%r10), %rdx      # index into A for current (i,j,k-1)
    # proceed with inner k loop (vectorized)
    shrq    $2, %r11                 # number of 4-element groups
    testq   %r11, %r11
    je      .Lscalar_B
    xorl    %eax, %eax
.Lvec_B:
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi               # index in A for i,j,k
    shlq    $3, %rsi                 # byte offset
    addq    %r13, %rsi

    # Load A[i+1,j,k..k+3]
    movq    %r8, %rdi
    addq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r13, %rdi
    vmovupd (%rdi), %ymm0
    # Load A[i-1,j,k..k+3]
    movq    %r8, %rdi
    subq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r13, %rdi
    vmovupd (%rdi), %ymm1
    # Load A[i,j,k..k+3]
    vmovupd (%rsi), %ymm2
    # Compute first term: 0.125*(A[i+1]-2*A[i]+A[i-1])
    vsubpd  %ymm2, %ymm0, %ymm3
    vsubpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm0
    vsubpd  %ymm2, %ymm2, %ymm5
    vmulpd  %ymm15, %ymm2, %ymm5
    vsubpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    # Load A[i,j+1,k..k+3]
    movq    %r9, %rdi
    addq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r13, %rsi2
    vmovupd (%rsi2), %ymm1
    # Load A[i,j-1,k..k+3]
    movq    %r9, %rdi
    subq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r13, %rsi2
    vmovupd (%rsi2), %ymm3

    # Compute second term: 0.125*(A[i,j+1]-2*A[i,j]+A[i,j-1])
    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vsubpd  %ymm2, %ymm2, %ymm4
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # Load A[i,j,k+1..k+4]
    leaq    8(%rsi), %rdi
    vmovupd (%rdi), %ymm1
    # Load A[i,j,k-1..k+2]
    leaq    -8(%rsi), %rdi
    vmovupd (%rdi), %ymm3

    # Third term: 0.125*(A[i,j,k+1]-2*A[i,j,k]+A[i,j,k-1])
    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vsubpd  %ymm2, %ymm2, %ymm4
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # Add center A[i,j,k]
    vaddpd  %ymm2, %ymm0, %ymm0

    # Store to B
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %rax
    decq    %r11
    jnz     .Lvec_B

.Lscalar_B:
    # scalar remainder (k loop mod 4)
    movq    %r12, %r11
    subq    $2, %r11
    andq    $3, %r11
    testq   %r11, %r11
    je      .Lnext_j_B
.Lrem_B:
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r13, %rsi

    vmovsd  (%rsi), %xmm0
    # A[i+1]
    movq    %r8, %rdi
    addq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r13, %rdi
    vmovsd  (%rdi), %xmm1
    # A[i-1]
    movq    %r8, %rdi
    subq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r13, %rdi
    vmovsd  (%rdi), %xmm2

    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm1
    vmovsd  .L_2(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    # A[i,j+1]
    movq    %r9, %rdi
    addq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r13, %rsi2
    vmovsd  (%rsi2), %xmm3
    # A[i,j-1]
    movq    %r9, %rdi
    subq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r13, %rsi2
    vmovsd  (%rsi2), %xmm4

    vsubsd  %xmm0, %xmm3, %xmm5
    vsubsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm3
    vmovsd  .L_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vsubsd  %xmm6, %xmm3, %xmm3
    vmovsd  .L_125(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1

    # A[i,j,k+1]
    leaq    8(%rsi), %rdi
    vmovsd  (%rdi), %xmm3
    # A[i,j,k-1]
    leaq    -8(%rsi), %rdi
    vmovsd  (%rdi), %xmm4

    vsubsd  %xmm0, %xmm3, %xmm5
    vsubsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm3
    vmovsd  .L_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vsubsd  %xmm6, %xmm3, %xmm3
    vmovsd  .L_125(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    # store to B
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi
    vmovsd  %xmm1, (%rsi)

    incq    %rax
    decq    %r11
    jnz     .Lrem_B

.Lnext_j_B:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lj_loop_B

    incq    %r8
    cmpq    %r12, %r8
    jl      .Li_loop_B
.Lskip_B:

    # B -> A update (similar structure, swap A and B)
    movq    $1, %r8
    cmpq    $2, %r12
    jle     .Ldone_t
.Li_loop_A:
    movq    $1, %r9
.Lj_loop_A:
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax

    movq    $1, %r10
    movq    %r12, %r11
    subq    $2, %r11
    leaq    (%rax,%r10), %rcx
    leaq    -1(%rax,%r10), %rdx
    shrq    $2, %r11
    testq   %r11, %r11
    je      .Lscalar_A
    xorl    %eax, %eax
.Lvec_A:
    # Use B as source, A as destination
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi

    movq    %r8, %rdi
    addq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r14, %rdi
    vmovupd (%rdi), %ymm0
    movq    %r8, %rdi
    subq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r14, %rdi
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2

    vsubpd  %ymm2, %ymm0, %ymm3
    vsubpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm0
    vsubpd  %ymm2, %ymm2, %ymm5
    vmulpd  %ymm15, %ymm2, %ymm5
    vsubpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    movq    %r9, %rdi
    addq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r14, %rsi2
    vmovupd (%rsi2), %ymm1
    movq    %r9, %rdi
    subq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r14, %rsi2
    vmovupd (%rsi2), %ymm3

    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vsubpd  %ymm2, %ymm2, %ymm4
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    leaq    8(%rsi), %rdi
    vmovupd (%rdi), %ymm1
    leaq    -8(%rsi), %rdi
    vmovupd (%rdi), %ymm3

    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vsubpd  %ymm2, %ymm2, %ymm4
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r13, %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %rax
    decq    %r11
    jnz     .Lvec_A

.Lscalar_A:
    movq    %r12, %r11
    subq    $2, %r11
    andq    $3, %r11
    testq   %r11, %r11
    je      .Lnext_j_A
.Lrem_A:
    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi

    vmovsd  (%rsi), %xmm0
    movq    %r8, %rdi
    addq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r14, %rdi
    vmovsd  (%rdi), %xmm1
    movq    %r8, %rdi
    subq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r9, %rdi
    imulq   %r12, %rdi
    addq    %rax, %rdi
    shlq    $3, %rdi
    addq    %r14, %rdi
    vmovsd  (%rdi), %xmm2

    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm1
    vmovsd  .L_2(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    movq    %r9, %rdi
    addq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r14, %rsi2
    vmovsd  (%rsi2), %xmm3
    movq    %r9, %rdi
    subq    $1, %rdi
    movq    %r8, %rsi2
    imulq   %r12, %rsi2
    addq    %rdi, %rsi2
    imulq   %r12, %rsi2
    addq    %rax, %rsi2
    shlq    $3, %rsi2
    addq    %r14, %rsi2
    vmovsd  (%rsi2), %xmm4

    vsubsd  %xmm0, %xmm3, %xmm5
    vsubsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm3
    vmovsd  .L_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vsubsd  %xmm6, %xmm3, %xmm3
    vmovsd  .L_125(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1

    leaq    8(%rsi), %rdi
    vmovsd  (%rdi), %xmm3
    leaq    -8(%rsi), %rdi
    vmovsd  (%rdi), %xmm4

    vsubsd  %xmm0, %xmm3, %xmm5
    vsubsd  %xmm4, %xmm3, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm3
    vmovsd  .L_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm0, %xmm6
    vsubsd  %xmm6, %xmm3, %xmm3
    vmovsd  .L_125(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    movq    %r8, %rsi
    imulq   %r12, %rsi
    addq    %r9, %rsi
    imulq   %r12, %rsi
    addq    %rax, %rsi
    shlq    $3, %rsi
    addq    %r13, %rsi
    vmovsd  %xmm1, (%rsi)

    incq    %rax
    decq    %r11
    jnz     .Lrem_A

.Lnext_j_A:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lj_loop_A

    incq    %r8
    cmpq    %r12, %r8
    jl      .Li_loop_A
.Ldone_t:
    decq    %r15
    jmp     .Lt_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.L_125: .double 0.125
.L_2:   .double 2.0
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits

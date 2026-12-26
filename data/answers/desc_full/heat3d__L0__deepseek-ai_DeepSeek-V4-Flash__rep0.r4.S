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
    subq    $8, %rsp

    movq    %rsi, %r12               # r12 = n
    movq    %rdx, %r13               # r13 = A
    movq    %rcx, %r14               # r14 = B
    movq    %rdi, %r15               # r15 = tsteps

    # Constants
    # xmm14 = 0.125, xmm15 = 0.25
    vmovsd  .L_125(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14
    vmovsd  .L_25(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Lt_loop:
    testq   %r15, %r15
    jle     .Ldone

    # A -> B update
    movq    $1, %r8                  # i = 1
    cmpq    $2, %r12
    jle     .Lskip_B

.Li_loop_B:
    movq    $1, %r9                  # j = 1
.Lj_loop_B:
    # base index = (i*n + j)*n
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax               # rax = base index (in elements) for A[i,j,0]

    # Vectorized k loop: process 4 elements at a time
    movq    $1, %r10                 # k = 1
    movq    %r12, %r11
    subq    $2, %r11                 # n-2 = max k index

    # Check if we can do any vector processing (need k+3 <= n-2)
    movq    %r11, %rcx
    subq    $3, %rcx                 # max starting k for vector
    cmpq    $1, %rcx
    jl      .Lscalar_B

.Lvec_B:
    # Compute byte offset for base: rax = element index, multiply by 8
    movq    %rax, %rsi
    addq    %r10, %rsi               # element index for A[i,j,k]
    shlq    $3, %rsi                 # byte offset

    # Load A[i,j,k..k+3] as center
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm0            # ymm0 = center

    # Load A[i+1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi               # + n for i+1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm1            # ymm1 = A[i+1]

    # Load A[i-1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi               # - n for i-1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm2            # ymm2 = A[i-1]

    # Sum neighbors for i direction
    vaddpd  %ymm1, %ymm2, %ymm3      # A[i+1] + A[i-1]

    # Load A[i,j+1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi               # + n for j+1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm1            # ymm1 = A[j+1]

    # Load A[i,j-1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi               # - n for j-1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm2            # ymm2 = A[j-1]

    # Add j neighbors
    vaddpd  %ymm1, %ymm2, %ymm4      # A[j+1] + A[j-1]
    vaddpd  %ymm3, %ymm4, %ymm3      # sum of i and j neighbors

    # Load A[i,j,k+1..k+4]
    movq    %rax, %rsi
    addq    %r10, %rsi
    incq    %rsi                     # k+1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm1            # ymm1 = A[k+1] (k+1..k+4)

    # Load A[i,j,k-1..k+2]
    movq    %rax, %rsi
    addq    %r10, %rsi
    decq    %rsi                     # k-1
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm2            # ymm2 = A[k-1] (k-1..k+2)

    # Add k neighbors
    vaddpd  %ymm1, %ymm2, %ymm4      # A[k+1] + A[k-1]
    vaddpd  %ymm3, %ymm4, %ymm3      # total neighbor sum

    # Compute result: 0.125 * neighbor_sum + 0.25 * center
    vmulpd  %ymm14, %ymm3, %ymm3     # 0.125 * neighbor_sum
    vmulpd  %ymm15, %ymm0, %ymm0     # 0.25 * center
    vaddpd  %ymm3, %ymm0, %ymm0      # result

    # Store to B
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovupd %ymm0, (%rdi)

    addq    $4, %r10
    cmpq    %rcx, %r10
    jle     .Lvec_B

.Lscalar_B:
    cmpq    %r11, %r10
    jg      .Lnext_j_B
.Lrem_B:
    # Scalar remainder
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm0            # center

    # A[i+1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1      # accumulate

    # A[i-1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1      # sum so far

    # A[i,j+1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # A[i,j-1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # A[i,j,k+1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    incq    %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # A[i,j,k-1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    decq    %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1      # xmm1 = neighbor sum

    # result = 0.125 * neighbor_sum + 0.25 * center
    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  .L_25(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store to B
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm0, (%rdi)

    incq    %r10
    cmpq    %r11, %r10
    jle     .Lrem_B

.Lnext_j_B:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lj_loop_B

    incq    %r8
    cmpq    %r12, %r8
    jl      .Li_loop_B
.Lskip_B:

    # B -> A update (same structure, swap A and B)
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
    movq    %r11, %rcx
    subq    $3, %rcx
    cmpq    $1, %rcx
    jl      .Lscalar_A

.Lvec_A:
    # Same as vec_B but read from B, write to A
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm0            # center from B

    # B[i+1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm1

    # B[i-1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm3

    # B[i,j+1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm1

    # B[i,j-1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3

    # B[i,j,k+1..k+4]
    movq    %rax, %rsi
    addq    %r10, %rsi
    incq    %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm1

    # B[i,j,k-1..k+2]
    movq    %rax, %rsi
    addq    %r10, %rsi
    decq    %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm2

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3

    vmulpd  %ymm14, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Store to A
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd %ymm0, (%rdi)

    addq    $4, %r10
    cmpq    %rcx, %r10
    jle     .Lvec_A

.Lscalar_A:
    cmpq    %r11, %r10
    jg      .Lnext_j_A
.Lrem_A:
    # scalar remainder for B->A
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm0

    # B[i+1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    # B[i-1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # B[i,j+1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # B[i,j-1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # B[i,j,k+1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    incq    %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    # B[i,j,k-1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    decq    %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1

    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  .L_25(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm0, (%rdi)

    incq    %r10
    cmpq    %r11, %r10
    jle     .Lrem_A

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
    .align 8
.L_125: .double 0.125
.L_25:  .double 0.25
    .section .note.GNU-stack,"",@progbits

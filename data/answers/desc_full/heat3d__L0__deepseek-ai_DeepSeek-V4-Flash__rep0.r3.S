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
    vmovsd  .L_125(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14
    vmovsd  .L_2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # t loop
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
    # base = (i*n + j)*n, but we'll compute bytes directly for loading
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    imulq   %r12, %rax               # rax = index base (elements)

    # k loop: 1 .. n-2 inclusive
    movq    $1, %r10                 # k = 1
    movq    %r12, %r11
    subq    $2, %r11                 # n-2 (last k)

    # vector loop: process 4 at a time while k+3 <= n-2
    movq    %r11, %rcx
    subq    $3, %rcx                 # max k start for vector
    movq    $1, %r10                 # current k
    cmpq    %r10, %rcx
    jl      .Lscalar_B

.Lvec_B:
    # compute byte offsets
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi                 # byte offset for A[i,j,k]
    movq    %r13, %rdx
    addq    %rsi, %rdx               # pointer to A[i,j,k]

    # load A[i+1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi               # + n (i+1)
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm0

    # load A[i-1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi               # - n (i-1)
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm1

    # load A[i,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm2

    # first term: 0.125*(A[i+1] - 2*A[i] + A[i-1])
    vsubpd  %ymm2, %ymm0, %ymm3
    vsubpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm0
    vmulpd  %ymm15, %ymm2, %ymm5
    vsubpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    # load A[i,j+1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi               # + n (j+1)
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm1

    # load A[i,j-1,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi               # - n (j-1)
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovupd (%rdi), %ymm3

    # second term
    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # load A[i,j,k+1..k+4]  -- careful, use the correct address
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    addq    $8, %rdi
    vmovupd (%rdi), %ymm1

    # load A[i,j,k-1..k+2]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    subq    $8, %rdi
    vmovupd (%rdi), %ymm3

    # third term
    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # add center
    vaddpd  %ymm2, %ymm0, %ymm0

    # store to B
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
    # scalar remainder: k from r10 to n-2
    cmpq    %r11, %r10
    jg      .Lnext_j_B
.Lrem_B:
    # compute pointer to A[i,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm0

    # A[i+1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm1

    # A[i-1,j,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2

    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm1
    vmovsd  .L_2(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    # A[i,j+1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm3

    # A[i,j-1,k]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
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

    # A[i,j,k+1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    addq    $8, %rdi
    vmovsd  (%rdi), %xmm3

    # A[i,j,k-1]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    subq    $8, %rdi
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
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm1, (%rdi)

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

    # B -> A update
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

    movq    %r12, %r11
    subq    $2, %r11
    movq    %r11, %rcx
    movq    $1, %r10
    subq    $3, %rcx
    cmpq    %r10, %rcx
    jl      .Lscalar_A

.Lvec_A:
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi

    # B[i+1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm0

    # B[i-1,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm1

    # B[i,j,k..k+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    vmovupd (%rdx), %ymm2

    vsubpd  %ymm2, %ymm0, %ymm3
    vsubpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm0
    vmulpd  %ymm15, %ymm2, %ymm5
    vsubpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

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
    vmovupd (%rdx), %ymm3

    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # B[i,j,k+1..k+4]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    addq    $8, %rdx
    vmovupd (%rdx), %ymm1

    # B[i,j,k-1..k+2]
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdx
    addq    %rsi, %rdx
    subq    $8, %rdx
    vmovupd (%rdx), %ymm3

    vsubpd  %ymm2, %ymm1, %ymm4
    vsubpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    vaddpd  %ymm2, %ymm0, %ymm0

    # store to A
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
    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm0

    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm1

    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm2

    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm1
    vmovsd  .L_2(%rip), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm3
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  .L_125(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1

    movq    %rax, %rsi
    addq    %r10, %rsi
    addq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    vmovsd  (%rdi), %xmm3

    movq    %rax, %rsi
    addq    %r10, %rsi
    subq    %r12, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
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

    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    addq    $8, %rdi
    vmovsd  (%rdi), %xmm3

    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r14, %rdi
    addq    %rsi, %rdi
    subq    $8, %rdi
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

    movq    %rax, %rsi
    addq    %r10, %rsi
    shlq    $3, %rsi
    movq    %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm1, (%rdi)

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
.L_2:   .double 2.0
    .section .note.GNU-stack,"",@progbits

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .text
    .globl jacobi1d
    .type jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    push %rbp
    mov  %rsp, %rbp
    push %rbx

    # ymm4 = broadcast 3.0 for divisions
    vbroadcastsd .Lthree(%rip), %ymm4

    movq %rsi, %rbx            # rbx = n (kept across timesteps)

.Ltloop:
    # ---------------- first inner loop ----------------
    # for i = 1 .. n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq %rbx, %r8
    subq $5, %r8               # r8 = n-5 : last i for which a full 4-wide
                               # vector block (i..i+3) stays <= n-2
    movq $1, %rax              # i = 1
    cmpq %r8, %rax
    jg  .Ltail1

.Lvec1:
    vmovupd -8(%rdx,%rax,8), %ymm0     # A[i-1 .. i+2]
    vmovupd  0(%rdx,%rax,8), %ymm1     # A[i   .. i+3]
    vmovupd  8(%rdx,%rax,8), %ymm2     # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vdivpd   %ymm4, %ymm0, %ymm0
    vmovupd  %ymm0, (%rcx,%rax,8)      # B[i .. i+3]
    addq     $4, %rax
    cmpq     %r8, %rax
    jle      .Lvec1

.Ltail1:
    movq %rbx, %r10
    subq $2, %r10              # r10 = n-2 (last index to write)
    cmpq %r10, %rax
    jg   .Ldone1

.Ls1:
    vmovsd  -8(%rdx,%rax,8), %xmm0     # A[i-1]
    vaddsd   0(%rdx,%rax,8), %xmm0, %xmm0   # + A[i]
    vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0   # + A[i+1]
    vdivsd   %xmm4, %xmm0, %xmm0
    vmovsd   %xmm0, (%rcx,%rax,8)      # B[i]
    incq     %rax
    cmpq     %r10, %rax
    jle      .Ls1

.Ldone1:
    # ---------------- second inner loop ----------------
    # for i = 1 .. n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq %rbx, %r8
    subq $5, %r8               # r8 = n-5
    movq $1, %rax              # i = 1
    cmpq %r8, %rax
    jg  .Ltail2

.Lvec2:
    vmovupd -8(%rcx,%rax,8), %ymm0     # B[i-1 .. i+2]
    vmovupd  0(%rcx,%rax,8), %ymm1     # B[i   .. i+3]
    vmovupd  8(%rcx,%rax,8), %ymm2     # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vdivpd   %ymm4, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx,%rax,8)      # A[i .. i+3]
    addq     $4, %rax
    cmpq     %r8, %rax
    jle      .Lvec2

.Ltail2:
    movq %rbx, %r10
    subq $2, %r10              # r10 = n-2
    cmpq %r10, %rax
    jg   .Ldone2

.Ls2:
    vmovsd  -8(%rcx,%rax,8), %xmm0     # B[i-1]
    vaddsd   0(%rcx,%rax,8), %xmm0, %xmm0   # + B[i]
    vaddsd   8(%rcx,%rax,8), %xmm0, %xmm0   # + B[i+1]
    vdivsd   %xmm4, %xmm0, %xmm0
    vmovsd   %xmm0, (%rdx,%rax,8)      # A[i]
    incq     %rax
    cmpq     %r10, %rax
    jle      .Ls2

.Ldone2:
    decq %rdi
    jnz  .Ltloop

    pop  %rbx
    vzeroupper
    leave
    ret
    .size jacobi1d, .-jacobi1d

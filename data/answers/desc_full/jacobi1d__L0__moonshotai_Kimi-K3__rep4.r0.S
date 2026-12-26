    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Only indices 1 .. n-2 are written; 0 and n-1 are fixed boundaries.

jacobi1d:
    vbroadcastsd .LC3(%rip), %ymm5      # ymm5 = {3.0, 3.0, 3.0, 3.0}
    leaq -1(%rsi), %r10                 # r10 = n-1   (iteration runs while i < n-1)
    xorl %r8d, %r8d                     # t = 0

.Ltloop:
    cmpq %rdi, %r8
    jge .Ldone

    # ---- sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    movl $1, %eax                       # i = 1
.Lbvec:
    leaq 4(%rax), %r9
    cmpq %r10, %r9                      # can we do i..i+3 ? (need i+4 <= n-1)
    jg .Lbscal
    vmovupd -8(%rdx,%rax,8), %ymm0      # A[i-1..i+2]
    vaddpd (%rdx,%rax,8), %ymm0, %ymm0  # + A[i..i+3]
    vaddpd 8(%rdx,%rax,8), %ymm0, %ymm0 # + A[i+1..i+4]
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        # B[i..i+3]
    addq $4, %rax
    jmp .Lbvec
.Lbscal:
    cmpq %r10, %rax
    jge .Lbdone
    vmovsd -8(%rdx,%rax,8), %xmm0       # A[i-1]
    vaddsd (%rdx,%rax,8), %xmm0, %xmm0  # + A[i]
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0 # + A[i+1]
    vdivsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)         # B[i]
    incq %rax
    jmp .Lbscal
.Lbdone:

    # ---- sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
    movl $1, %eax                       # i = 1
.Lavec:
    leaq 4(%rax), %r9
    cmpq %r10, %r9
    jg .Lascal
    vmovupd -8(%rcx,%rax,8), %ymm0      # B[i-1..i+2]
    vaddpd (%rcx,%rax,8), %ymm0, %ymm0  # + B[i..i+3]
    vaddpd 8(%rcx,%rax,8), %ymm0, %ymm0 # + B[i+1..i+4]
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)        # A[i..i+3]
    addq $4, %rax
    jmp .Lavec
.Lascal:
    cmpq %r10, %rax
    jge .Ladone
    vmovsd -8(%rcx,%rax,8), %xmm0       # B[i-1]
    vaddsd (%rcx,%rax,8), %xmm0, %xmm0  # + B[i]
    vaddsd 8(%rcx,%rax,8), %xmm0, %xmm0 # + B[i+1]
    vdivsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rax,8)         # A[i]
    incq %rax
    jmp .Lascal
.Ladone:

    incq %r8
    jmp .Ltloop

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits

# jacobi1d: 1-D Jacobi stencil update
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (t = 0; t < tsteps; t++) {
#     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
#     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
# }
#
# ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = B

    leaq -2(%r13), %rbp    # rbp = count = n - 2 (interior element count)

    testq %r12, %r12
    jle .Ldone
    testq %rbp, %rbp
    jle .Ldone

    vbroadcastsd .Lthree(%rip), %ymm15   # ymm15 = {3.0,3.0,3.0,3.0}

.Ltloop:
    # ---------- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------
    movq %r14, %rsi        # src = A
    movq %r15, %rdi        # dst = B
    movq %rbp, %r8         # remaining count
    xorq %rax, %rax        # rax = loop index offset (array index = 1+rax)

.Lv1:
    cmpq $4, %r8
    jl .Ls1
    leaq (%rsi,%rax,8), %r9
    vmovupd (%r9), %ymm0        # A[i-1 .. i+2]  (base at idx = rax)
    vmovupd 8(%r9), %ymm1       # A[i   .. i+3]
    vmovupd 16(%r9), %ymm2      # A[i+1 .. i+4]
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vdivpd %ymm15, %ymm3, %ymm3
    leaq 8(%rdi,%rax,8), %r9
    vmovupd %ymm3, (%r9)
    addq $4, %rax
    subq $4, %r8
    jmp .Lv1

.Ls1:
    testq %r8, %r8
    jle .Lpass1done
    leaq (%rsi,%rax,8), %r9
    vmovsd (%r9), %xmm0
    vmovsd 8(%r9), %xmm1
    vmovsd 16(%r9), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    leaq 8(%rdi,%rax,8), %r9
    vmovsd %xmm0, (%r9)
    incq %rax
    decq %r8
    jmp .Ls1

.Lpass1done:
    # ---------- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------
    movq %r15, %rsi        # src = B
    movq %r14, %rdi        # dst = A
    movq %rbp, %r8
    xorq %rax, %rax

.Lv2:
    cmpq $4, %r8
    jl .Ls2
    leaq (%rsi,%rax,8), %r9
    vmovupd (%r9), %ymm0
    vmovupd 8(%r9), %ymm1
    vmovupd 16(%r9), %ymm2
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vdivpd %ymm15, %ymm3, %ymm3
    leaq 8(%rdi,%rax,8), %r9
    vmovupd %ymm3, (%r9)
    addq $4, %rax
    subq $4, %r8
    jmp .Lv2

.Ls2:
    testq %r8, %r8
    jle .Lpass2done
    leaq (%rsi,%rax,8), %r9
    vmovsd (%r9), %xmm0
    vmovsd 8(%r9), %xmm1
    vmovsd 16(%r9), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    leaq 8(%rdi,%rax,8), %r9
    vmovsd %xmm0, (%r9)
    incq %rax
    decq %r8
    jmp .Ls2

.Lpass2done:
    decq %r12
    jnz .Ltloop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size jacobi1d, .-jacobi1d

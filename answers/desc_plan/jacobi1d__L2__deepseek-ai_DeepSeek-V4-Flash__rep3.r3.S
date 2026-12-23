    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %rbp          # rbp = n
    movq %rdi, %r12          # r12 = tsteps
    movq %rdx, %r13          # r13 = A base
    movq %rcx, %r14          # r14 = B base

    cmpq $3, %rbp
    jl .Ldone

    leaq -2(%rbp), %rbx     # rbx = n-2

    movsd .Lone_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter:
    # ---- Step 1: B from A ----
    movq %r13, %rdx
    addq $8, %rdx           # rdx = &A[1]
    movq %r14, %rcx
    addq $8, %rcx           # rcx = &B[1]

    movq %rbx, %r10         # remaining = m

    cmpq $4, %r10
    jl .Lb_remainder

.Lb_vec_loop:
    vmovupd -8(%rdx), %ymm0   # A[i-1..i+2]
    vmovupd (%rdx), %ymm1     # A[i..i+3]
    vmovupd 8(%rdx), %ymm2    # A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)     # B[i..i+3]

    addq $32, %rdx
    addq $32, %rcx
    subq $4, %r10
    cmpq $4, %r10
    jge .Lb_vec_loop

.Lb_remainder:
    testq %r10, %r10
    jz .Lb_done

.Lb_scalar:
    movsd -8(%rdx), %xmm0
    addsd (%rdx), %xmm0
    addsd 8(%rdx), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    decq %r10
    jnz .Lb_scalar

.Lb_done:

    # ---- Step 2: A from B (new) ----
    movq %r13, %rdx
    addq $8, %rdx           # rdx = &A[1]
    movq %r14, %rcx
    addq $8, %rcx           # rcx = &B[1]

    movq %rbx, %r10

    cmpq $4, %r10
    jl .La_remainder

.La_vec_loop:
    vmovupd -8(%rcx), %ymm0   # B[i-1..i+2]
    vmovupd (%rcx), %ymm1     # B[i..i+3]
    vmovupd 8(%rcx), %ymm2    # B[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq $32, %rdx
    addq $32, %rcx
    subq $4, %r10
    cmpq $4, %r10
    jge .La_vec_loop

.La_remainder:
    testq %r10, %r10
    jz .La_done

.La_scalar:
    movsd -8(%rcx), %xmm0
    addsd (%rcx), %xmm0
    addsd 8(%rcx), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdx)
    addq $8, %rdx
    addq $8, %rcx
    decq %r10
    jnz .La_scalar

.La_done:

    decq %r12
    jnz .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lone_third:
    .double 0.33333333333333333333

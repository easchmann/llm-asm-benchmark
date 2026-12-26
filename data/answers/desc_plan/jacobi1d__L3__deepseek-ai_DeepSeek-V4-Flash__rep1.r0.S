    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r14          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    # load 1/3 constant once
    leaq .Lc_one_third(%rip), %rax
    vbroadcastsd (%rax), %ymm5

    # m = n - 2
    leaq -2(%rbx), %r9

    # outer loop over tsteps
.Louter:
    testq %r14, %r14
    jz .Ldone

    # ---- A -> B (first half) ----
    movq $1, %r8              # interior index i = 1
    leaq -4(%r9), %r10        # max i for vector: n-6
    cmpq %r8, %r10
    jl .Lscalar_ab

.Lvector_ab:
    # load three vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    movq %r8, %rax
    vmovupd -8(%r12, %rax, 8), %ymm0   # A[i-1..i+2]
    vmovupd (%r12, %rax, 8), %ymm1     # A[i..i+3]
    vmovupd 8(%r12, %rax, 8), %ymm2    # A[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r13, %rax, 8)     # store B[i..i+3]

    addq $4, %r8
    cmpq %r8, %r10
    jge .Lvector_ab

.Lscalar_ab:
    # scalar remainder: from i to n-2
    cmpq %r9, %r8
    jg .Lforward_done

.Lscalar_ab_loop:
    movq %r8, %rax
    movsd -8(%r12, %rax, 8), %xmm0   # A[i-1]
    addsd (%r12, %rax, 8), %xmm0     # + A[i]
    addsd 8(%r12, %rax, 8), %xmm0    # + A[i+1]
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r13, %rax, 8)     # B[i]
    incq %r8
    cmpq %r9, %r8
    jle .Lscalar_ab_loop

.Lforward_done:

    # ---- B -> A (second half) ----
    movq $1, %r8
    leaq -4(%r9), %r10
    cmpq %r8, %r10
    jl .Lscalar_ba

.Lvector_ba:
    movq %r8, %rax
    vmovupd -8(%r13, %rax, 8), %ymm0   # B[i-1..i+2]
    vmovupd (%r13, %rax, 8), %ymm1     # B[i..i+3]
    vmovupd 8(%r13, %rax, 8), %ymm2    # B[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r12, %rax, 8)     # store A[i..i+3]

    addq $4, %r8
    cmpq %r8, %r10
    jge .Lvector_ba

.Lscalar_ba:
    cmpq %r9, %r8
    jg .Lbackward_done

.Lscalar_ba_loop:
    movq %r8, %rax
    movsd -8(%r13, %rax, 8), %xmm0   # B[i-1]
    addsd (%r13, %rax, 8), %xmm0     # + B[i]
    addsd 8(%r13, %rax, 8), %xmm0    # + B[i+1]
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r12, %rax, 8)     # A[i]
    incq %r8
    cmpq %r9, %r8
    jle .Lscalar_ba_loop

.Lbackward_done:

    decq %r14
    jmp .Louter

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lc_one_third:
    .double 0.33333333333333333333

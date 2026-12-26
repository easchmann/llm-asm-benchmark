.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
# Uses AVX2
# No external calls; saves callee-saved registers

# Define constant in .rodata once
.section .rodata
.align 8
.Lc_one_third:
    .double 0.3333333333333333
.text

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved
    movq %rdi, %rbp          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r12          # A base
    movq %rcx, %r13          # B base

    # r14 = n-2 (interior count)
    movq %rbx, %r14
    subq $2, %r14

    # Load 1/3 into ymm15 for vector multiply
    vbroadcastsd .Lc_one_third(%rip), %ymm15

    # Outer loop counter
    xorl %r15d, %r15d

.Louter_loop:
    cmpq %r15, %rbp
    jle .Ldone

    # === Pass 1: B from A ===
    leaq 8(%r12), %r8       # A_src = A+1
    leaq 8(%r13), %r9       # B_dst = B+1

    movq %r14, %rax
    shrq $2, %rax           # vector_count = (n-2)/4
    testq %rax, %rax
    jz .Lscalar_pass1

    xorl %ecx, %ecx
.Lvector_loop_B:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    incq %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop_B

    movq %r14, %rdx
    andq $3, %rdx
.Lscalar_tail_B:
    testq %rdx, %rdx
    jz .Lpass1_done
    movsd -8(%r8), %xmm0
    addsd (%r8), %xmm0
    addsd 8(%r8), %xmm0
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lscalar_tail_B

.Lpass1_done:

    # === Pass 2: A from B ===
    leaq 8(%r13), %r8       # B_src = B+1
    leaq 8(%r12), %r9       # A_dst = A+1

    movq %r14, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .Lscalar_pass2

    xorl %ecx, %ecx
.Lvector_loop_A:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    incq %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop_A

    movq %r14, %rdx
    andq $3, %rdx
.Lscalar_tail_A:
    testq %rdx, %rdx
    jz .Lpass2_done
    movsd -8(%r8), %xmm0
    addsd (%r8), %xmm0
    addsd 8(%r8), %xmm0
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lscalar_tail_A

.Lpass2_done:

    incq %r15
    jmp .Louter_loop

.Lscalar_pass1:
.Lscalar_pass2:
    # If no vector blocks, fall back to pure scalar for both passes
    leaq 8(%r12), %r8
    leaq 8(%r13), %r9
    movq %r14, %rdx
.Lpure_scalar_B:
    testq %rdx, %rdx
    jz .Ldone_scalar_B
    movsd -8(%r8), %xmm0
    addsd (%r8), %xmm0
    addsd 8(%r8), %xmm0
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lpure_scalar_B
.Ldone_scalar_B:

    leaq 8(%r13), %r8
    leaq 8(%r12), %r9
    movq %r14, %rdx
.Lpure_scalar_A:
    testq %rdx, %rdx
    jz .Ldone
    movsd -8(%r8), %xmm0
    addsd (%r8), %xmm0
    addsd 8(%r8), %xmm0
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lpure_scalar_A

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

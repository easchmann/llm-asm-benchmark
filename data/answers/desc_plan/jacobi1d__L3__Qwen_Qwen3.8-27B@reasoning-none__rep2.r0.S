# jacobi1d - x86-64 Linux, System V ABI
# void jacobi1d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    test    %rdi, %rdi
    jle     .Lexit
    cmpq    $3, %rsi
    jl      .Lexit

    movsd   .Lone_third(%rip), %xmm3   # 1/3

    movq    %rdi, %r15                 # r15 = tsteps (outer loop counter)

.Louter:
    # === A -> B: for i in 1..n-2, B[i] = (A[i-1]+A[i]+A[i+1])/3 ===
    # r12 = i (index), r13 = &A[i], r14 = &B[i]
    movq    $1, %r12                    # i = 1
    lea     8(%rdx), %r13               # &A[1]
    lea     8(%rcx), %r14               # &B[1]
    lea     -1(%rsi), %r10              # n-1 (exclusive upper bound)

.Lab_loop:
    cmpq    %r10, %r12
    jge     .Lab_done
    # i < n-1, i.e., i <= n-2
    movsd   -8(%r13), %xmm0             # A[i-1]
    movsd   (%r13),   %xmm1             # A[i]
    movsd   8(%r13),  %xmm2             # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r14)               # B[i] = result

    addq    $8, %r13
    addq    $8, %r14
    incq    %r12
    jmp     .Lab_loop

.Lab_done:

    # === B -> A: for i in 1..n-2, A[i] = (B[i-1]+B[i]+B[i+1])/3 ===
    movq    $1, %r12                    # i = 1
    lea     8(%rcx), %r13               # &B[1]
    lea     8(%rdx), %r14               # &A[1]

.Lba_loop:
    cmpq    %r10, %r12
    jge     .Lba_done
    movsd   -8(%r13), %xmm0             # B[i-1]
    movsd   (%r13),   %xmm1             # B[i]
    movsd   8(%r13),  %xmm2             # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r14)               # A[i] = result

    addq    $8, %r13
    addq    $8, %r14
    incq    %r12
    jmp     .Lba_loop

.Lba_done:

    decq    %r15
    jnz     .Louter

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lone_third:
    .double 0.333333333333333314829616256247
    .section .text
    .size jacobi1d, .-jacobi1d

.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.LC0: .double 0x3FD5555555555555   # 1/3 (double)

.text
jacobi1d:
    # Prologue: save callee-saved registers and align stack
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # Load reciprocal constant into ymm4 (broadcast)
    vbroadcastsd .LC0(%rip), %ymm4

.Louter_loop:
    # ------------------------------------------------------------------
    # Phase 1: update B[i] for i=1..n-2 from A
    # ------------------------------------------------------------------
    movq $1, %rax                # i = 1
    leaq -2(%r13), %r8           # last = n-2
    leaq -3(%r8), %r9            # max_i_full = last-3 (for 4-wide vector)

    # If i > last, skip B update (should not happen for valid n)
    cmpq %r8, %rax
    jg .Lskip_B

    # Vector loop: process 4 elements at a time using AVX2
    cmpq %rax, %r9
    jl .Lscalar_B

.Lvec_loop_B:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%r14,%rax,8), %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vmovupd 8(%r14,%rax,8), %ymm2

    # sum = A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # multiply by 1/3
    vmulpd %ymm4, %ymm0, %ymm0

    # store to B[i..i+3]
    vmovupd %ymm0, (%r15,%rax,8)

    addq $4, %rax
    cmpq %r9, %rax
    jle .Lvec_loop_B

.Lscalar_B:
    # Remaining scalar elements (if any)
    cmpq %r8, %rax
    jg .Ldone_B

.Lscalar_loop_B:
    vmovsd -8(%r14,%rax,8), %xmm0
    vaddsd (%r14,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r14,%rax,8), %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq %r8, %rax
    jle .Lscalar_loop_B

.Ldone_B:
.Lskip_B:

    # ------------------------------------------------------------------
    # Phase 2: update A[i] for i=1..n-2 from B (now updated)
    # ------------------------------------------------------------------
    movq $1, %rax                # i = 1
    # max_i_full and last already in r8, r9

    # If i > last, skip A update (should not happen)
    cmpq %r8, %rax
    jg .Lskip_A

    # Vector loop
    cmpq %rax, %r9
    jl .Lscalar_A

.Lvec_loop_A:
    vmovupd -8(%r15,%rax,8), %ymm0   # B[i-1..i+2]
    vmovupd (%r15,%rax,8), %ymm1      # B[i..i+3]
    vmovupd 8(%r15,%rax,8), %ymm2     # B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)      # store to A

    addq $4, %rax
    cmpq %r9, %rax
    jle .Lvec_loop_A

.Lscalar_A:
    cmpq %r8, %rax
    jg .Ldone_A

.Lscalar_loop_A:
    vmovsd -8(%r15,%rax,8), %xmm0
    vaddsd (%r15,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r15,%rax,8), %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rax,8)
    incq %rax
    cmpq %r8, %rax
    jle .Lscalar_loop_A

.Ldone_A:
.Lskip_A:

    # Decrement tsteps; loop if not zero
    decq %r12
    jne .Louter_loop

    # Clear upper halves of YMM registers (good practice)
    vzeroupper

    # Epilogue: restore callee-saved registers and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d

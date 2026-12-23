.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A base
    movq %rcx, %r14          # B base

    # Check n <= 2 -> return
    cmpq $3, %r12
    jl .Lend

    # interior = n - 2
    leaq -2(%r12), %r15      # r15 = interior

    # vector count = interior >> 2
    movq %r15, %rax
    shrq $2, %rax            # vec_count
    andq $3, %r15            # rem = interior & 3
    movq %rax, %rbp          # keep vec_count in rbp (callee-saved, safe)

    # Initialize pointers for step 1: source = A, dest = B
    # We'll use r8 for source pointer, r9 for destination
    # Vector loop start at A[1]

.Louter:
    testq %rbx, %rbx
    jz .Lend
    decq %rbx

    # ----- Step 1: B = (A[i-1] + A[i] + A[i+1]) / 3 -----
    leaq 8(%r13), %r8        # r8 = A + 8 = A[1]
    leaq 8(%r14), %r9        # r9 = B + 8 = B[1]

    movq %rbp, %rcx          # vec_count
    testq %rcx, %rcx
    jz .Ltail1

    # Preload reciprocal of 3
    movsd .Lone_third(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7

.Lvec1:
    vmovupd -8(%r8), %ymm0   # A[i-1]
    vmovupd (%r8), %ymm1     # A[i]
    vmovupd 8(%r8), %ymm2    # A[i+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .Lvec1

.Ltail1:
    # scalar tail for remaining 0..3 elements
    movq %r15, %rcx
    testq %rcx, %rcx
    jz .Lstep2

    movsd .Lone_third(%rip), %xmm7

.Lscalar1:
    movsd -8(%r8), %xmm0     # A[i-1]
    addsd (%r8), %xmm0       # + A[i]
    addsd 8(%r8), %xmm0      # + A[i+1]
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rcx
    jnz .Lscalar1

.Lstep2:
    # ----- Step 2: A = (B[i-1] + B[i] + B[i+1]) / 3 -----
    leaq 8(%r14), %r8        # r8 = B + 8 = B[1]
    leaq 8(%r13), %r9        # r9 = A + 8 = A[1]

    movq %rbp, %rcx
    testq %rcx, %rcx
    jz .Ltail2

    movsd .Lone_third(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7

.Lvec2:
    vmovupd -8(%r8), %ymm0
    vmovupd (%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .Lvec2

.Ltail2:
    movq %r15, %rcx
    testq %rcx, %rcx
    jz .Louter

    movsd .Lone_third(%rip), %xmm7

.Lscalar2:
    movsd -8(%r8), %xmm0
    addsd (%r8), %xmm0
    addsd 8(%r8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rcx
    jnz .Lscalar2

    jmp .Louter

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333

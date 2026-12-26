    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rsi, %rbp          # rbp = n
    movq %rdi, %r12          # r12 = tsteps
    movq %rdx, %r13          # r13 = A (preserve base)

    # Defensive check: if n < 3, return
    cmpq $3, %rbp
    jl .Ldone

    # precompute m = n - 2  (number of interior points)
    leaq -2(%rbp), %rbx     # rbx = n-2

    # load constant 1/3
    movsd .Lone_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter:
    movq %r13, %rdx          # rdx = A
    movq %rcx, %rdi          # rdi = B  (use rdi as B pointer temp)

    # -------- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 --------
    movq $1, %r9             # i = 1
    movq %rbx, %r10          # remaining = m
    cmpq $4, %r10
    jl .Lb_remainder_init

.Lb_vec_loop:
    # vector load A[i-1], A[i], A[i+1] for i = r9
    vmovupd -8(%rdx), %ymm0       # A[i-1..i+2] relative to current i
    vmovupd (%rdx), %ymm1         # A[i..i+3]
    vmovupd 8(%rdx), %ymm2        # A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0    # sum = A[i-1] + A[i]
    vaddpd %ymm2, %ymm0, %ymm0    # sum += A[i+1]
    vmulpd %ymm15, %ymm0, %ymm0   # * (1/3)
    vmovupd %ymm0, (%rdi)         # store B[i..i+3]
    addq $32, %rdx                # advance A by 4 doubles
    addq $32, %rdi                # advance B by 4 doubles
    addq $4, %r9                  # i += 4
    subq $4, %r10                 # remaining -= 4
    cmpq $4, %r10
    jge .Lb_vec_loop

.Lb_remainder_init:
    # scalar remainder for B
    testq %r10, %r10
    jz .Lb_done

.Lb_scalar_loop:
    movsd -8(%rdx), %xmm0        # A[i-1]
    addsd (%rdx), %xmm0          # + A[i]
    addsd 8(%rdx), %xmm0         # + A[i+1]
    mulsd %xmm15, %xmm0          # * (1/3)
    movsd %xmm0, (%rdi)          # B[i]
    addq $8, %rdx
    addq $8, %rdi
    incq %r9
    decq %r10
    jnz .Lb_scalar_loop

.Lb_done:

    # -------- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 --------
    movq %r13, %rdx          # rdx = A
    movq %rcx, %rdi          # rdi = B

    movq $1, %r9             # i = 1
    movq %rbx, %r10          # remaining = m
    cmpq $4, %r10
    jl .La_remainder_init

.La_vec_loop:
    vmovupd -8(%rdi), %ymm0       # B[i-1..i+2]
    vmovupd (%rdi), %ymm1         # B[i..i+3]
    vmovupd 8(%rdi), %ymm2        # B[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)         # store A[i..i+3]
    addq $32, %rdi
    addq $32, %rdx
    addq $4, %r9
    subq $4, %r10
    cmpq $4, %r10
    jge .La_vec_loop

.La_remainder_init:
    testq %r10, %r10
    jz .La_done

.La_scalar_loop:
    movsd -8(%rdi), %xmm0        # B[i-1]
    addsd (%rdi), %xmm0          # + B[i]
    addsd 8(%rdi), %xmm0         # + B[i+1]
    mulsd %xmm15, %xmm0          # * (1/3)
    movsd %xmm0, (%rdx)          # A[i]
    addq $8, %rdi
    addq $8, %rdx
    incq %r9
    decq %r10
    jnz .La_scalar_loop

.La_done:

    decq %r12
    jnz .Louter

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lone_third:
    .double 0.33333333333333333333

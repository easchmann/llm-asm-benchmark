    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = tsteps
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B

    # validate: tsteps>=1, n>=3
    testq %r12, %r12
    jle .Ldone
    cmpq $3, %r13
    jl .Ldone

    # Load constant 3.0
    movabsq $0x4008000000000000, %rax
    vmovq %rax, %xmm10
    vbroadcastsd %xmm10, %ymm11    # 4 x 3.0

    # inner count = n - 2
    movq %r13, %rcx
    subq $2, %rcx                  # rcx = n-2

    movq %rcx, %r9
    andq $-8, %r9                  # r9 = vectorized count (multiple of 8)

.Ltime_loop:
    # ---- Phase 1: read A, write B ----
    leaq 8(%r14), %rsi             # src ptr = A + 1 (points at A[i])
    leaq 8(%r15), %rdi             # dst ptr = B + 1

    movq %r9, %r8
    testq %r8, %r8
    jz .Lt1

.Lv1:
    # i from 0..7 relative to current rsi
    # load A[i..i+7]  (ymm0)
    # need A[i-1..i+6]  = (r14)[src-8 .. src+48] = A[i-1..i+6]
    # need A[i+1..i+8]  = A[i+1..i+8]
    vmovupd -8(%rsi), %ymm0       # A[i-1..i+2]
    vmovupd 24(%rsi), %ymm1       # A[i+3..i+6]
    vmovupd (%rsi),   %ymm2       # A[i..i+3]
    vmovupd 32(%rsi), %ymm3       # A[i+4..i+7]
    vmovupd 8(%rsi),  %ymm4       # A[i+1..i+4]
    vmovupd 40(%rsi), %ymm5       # A[i+5..i+8]

    # sum_lo = ymm0 + ymm2 + ymm4   -> B[i..i+3]
    vaddpd %ymm2, %ymm0, %ymm6
    vaddpd %ymm6, %ymm4, %ymm6
    vdivpd %ymm11, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi)

    # sum_hi = ymm1 + ymm3 + ymm5   -> B[i+4..i+7]
    vaddpd %ymm3, %ymm1, %ymm7
    vaddpd %ymm7, %ymm5, %ymm7
    vdivpd %ymm11, %ymm7, %ymm7
    vmovupd %ymm7, 32(%rdi)

    addq $64, %rsi
    addq $64, %rdi
    subq $8, %r8
    jnz .Lv1

.Lt1:
    # scalar tail for phase 1
    movq %rcx, %r8
    subq %r9, %r8                  # remaining
    testq %r8, %r8
    jle .Lp2

.Ls1:
    vmovsd -8(%rsi), %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd 8(%rsi), %xmm0, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Ls1

.Lp2:
    # ---- Phase 2: read B, write A ----
    leaq 8(%r15), %rsi             # src ptr = B + 1
    leaq 8(%r14), %rdi             # dst ptr = A + 1

    movq %r9, %r8
    testq %r8, %r8
    jz .Lt2

.Lv2:
    vmovupd -8(%rsi), %ymm0
    vmovupd 24(%rsi), %ymm1
    vmovupd (%rsi),   %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd 8(%rsi),  %ymm4
    vmovupd 40(%rsi), %ymm5

    vaddpd %ymm2, %ymm0, %ymm6
    vaddpd %ymm6, %ymm4, %ymm6
    vdivpd %ymm11, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi)

    vaddpd %ymm3, %ymm1, %ymm7
    vaddpd %ymm7, %ymm5, %ymm7
    vdivpd %ymm11, %ymm7, %ymm7
    vmovupd %ymm7, 32(%rdi)

    addq $64, %rsi
    addq $64, %rdi
    subq $8, %r8
    jnz .Lv2

.Lt2:
    movq %rcx, %r8
    subq %r9, %r8
    testq %r8, %r8
    jle .Lchk

.Ls2:
    vmovsd -8(%rsi), %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd 8(%rsi), %xmm0, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Ls2

.Lchk:
    decq %r12
    jnz .Ltime_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

    .size jacobi1d, .-jacobi1d

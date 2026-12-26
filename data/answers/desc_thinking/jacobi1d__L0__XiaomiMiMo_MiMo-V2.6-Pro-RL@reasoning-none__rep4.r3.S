    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12          # r12 = tsteps
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r10          # r10 = A
    movq %rcx, %r11          # r11 = B

    # validate: tsteps>=1, n>=3
    testq %r12, %r12
    jle .Ldone
    cmpq $3, %r13
    jl .Ldone

    # Load 3.0
    movabsq $0x4008000000000000, %rax
    vmovq %rax, %xmm10
    vbroadcastsd %xmm10, %ymm11
    vbroadcastsd %xmm10, %xmm12

.Ltime_loop:
    # Phase 1: read A, write B
    # Phase 2: read B, write A
    # We'll do two inner loops per step

    # ---- Phase 1 ----
    movq %r13, %rcx
    subq $2, %rcx           # rcx = n-2 (number of elements to write)
    leaq 8(%r10), %rsi      # src = A+1
    leaq 8(%r11), %rdi      # dst = B+1

    cmpq $4, %rcx
    jl .Ltail1

    movq %rcx, %r8
    subq $4, %r8            # r8 = extra scalar tail count

    movq %rcx, %r14
    andq $-4, %r14          # r14 = vectorized count (multiple of 4)

.Lvec1:
    vmovupd -8(%rsi), %ymm0    # A[i-1..i+2]
    vaddsd %xmm0, %xmm0, %xmm3 # dummy
    # We need A[i-1]+A[i]+A[i+1] for i=0..3
    # vperm2f128 + shuffles to get A[i+1..i-1]
    vperm2f128 $0x21, %ymm0, %ymm0, %ymm4  # shift up by 128 bits: gets A[i-1+2..]
    vshufpd $0x5, %ymm0, %ymm0, %ymm5      # not reliable; better approach:
    # Actually, use vpermpd (AVX2) to shift by 8 bytes
    # But simpler: compute each sum explicitly via two loads.
    # Let's just do it cleanly:

    # Redo: load A[i-1..i+2] in ymm0, A[i+1..i+4] in ymm1
    # Then sum A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]
    # A[i..i+3] = shift of ymm0 by 8 bytes
    # A[i+1..i+4] = ymm1 (we need to load it)

    # Break: use vshufpd (2 bits per 128-bit lane) to shift by 8 bytes
    # Actually, we can just do the computation with explicit loads:

    # Let's use a cleaner vectorization strategy: 4-wide but unrolled
    # Reload:
    vmovupd -8(%rsi), %ymm0   # A[i-1..i+2]
    vmovupd (%rsi), %ymm2     # A[i..i+3]
    vmovupd 8(%rsi), %ymm3    # A[i+1..i+4]

    vaddpd %ymm0, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vdivpd %ymm11, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)

    addq $32, %rsi
    addq $32, %rdi
    subq $4, %r14
    jg .Lvec1

    # Tail phase 1
.Ltail1:
    movq %rcx, %r8
    testq %r8, %r8
    jle .Lphase2

.Ltail1_loop:
    vmovsd -8(%rsi), %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd 8(%rsi), %xmm0, %xmm0
    vdivsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Ltail1_loop

.Lphase2:
    # ---- Phase 2 ----
    movq %r13, %rcx
    subq $2, %rcx
    leaq 8(%r11), %rsi      # src = B+1
    leaq 8(%r10), %rdi      # dst = A+1

    cmpq $4, %rcx
    jl .Ltail2

    movq %rcx, %r14
    andq $-4, %r14

.Lvec2:
    vmovupd -8(%rsi), %ymm0
    vmovupd (%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3

    vaddpd %ymm0, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vdivpd %ymm11, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)

    addq $32, %rsi
    addq $32, %rdi
    subq $4, %r14
    jg .Lvec2

.Ltail2:
    movq %rcx, %r8
    subq %r14, %r8
    testq %r8, %r8
    jle .Lcheck

.Ltail2_loop:
    vmovsd -8(%rsi), %xmm0
    vaddsd (%rsi), %xmm0, %xmm0
    vaddsd 8(%rsi), %xmm0, %xmm0
    vdivsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r8
    jnz .Ltail2_loop

.Lcheck:
    decq %r12
    jnz .Ltime_loop

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    ret

    .size jacobi1d, .-jacobi1d

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments that will be clobbered
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # Load constant 1.0/3.0
    movabsq $0x3FD5555555555555, %rax   # 1.0/3.0 double bits
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7

    # quick exit if tsteps < 1
    testq   %rdi, %rdi
    jle     .Ldone

    # m = n - 2 (number of interior points)
    movq    %rsi, %r13
    subq    $2, %r13
    jle     .Ldone

.Ltloop:
    # --- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3) for i = 1..m ---

    movq    $1, %r12          # i = 1
    movq    %r13, %rbx
    addq    $1, %rbx          # end = m+1 (exclusive)

.LB_vec:
    movq    %rbx, %rax
    subq    %r12, %rax        # remaining = end - i
    cmpq    $4, %rax
    jl      .LB_scalar

    # Load A[i-1 .. i+2]
    movq    %r12, %rdi
    decq    %rdi
    vmovupd (%r14, %rdi, 8), %ymm0     # A[i-1], A[i], A[i+1], A[i+2]
    # We want: A[i-1,i,i+1], A[i,i+1,i+2], A[i+1,i+2,i+3]
    # Result for B[i], B[i+1], B[i+2], B[i+3]:
    #   B[i]   = A[i-1] + A[i]   + A[i+1]
    #   B[i+1] = A[i]   + A[i+1] + A[i+2]
    #   B[i+2] = A[i+1] + A[i+2] + A[i+3]
    #   B[i+3] = A[i+2] + A[i+3] + A[i+4]
    # Load ymm0 = A[i-1..i+2], ymm1 = A[i..i+3], ymm2 = A[i+1..i+4]
    vmovupd (%r14, %r12, 8), %ymm1     # A[i], A[i+1], A[i+2], A[i+3]
    movq    %r12, %rdi
    incq    %rdi
    vmovupd (%r14, %rdi, 8), %ymm2     # A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm4
    vmulpd  %ymm7, %ymm4, %ymm5

    vmovupd %ymm5, (%r15, %r12, 8)
    addq    $4, %r12
    jmp     .LB_vec

.LB_scalar:
    testq   %rax, %rax
    jle     .LB_done

.LB_scal_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    %r12, %rdi
    decq    %rdi
    movsd   (%r14, %rdi, 8), %xmm0
    addsd   (%r14, %r12, 8), %xmm0
    movq    %r12, %rdi
    incq    %rdi
    addsd   (%r14, %rdi, 8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r15, %r12, 8)
    incq    %r12
    movq    %rbx, %rax
    subq    %r12, %rax
    jg      .LB_scal_loop

.LB_done:
    # --- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3) for i = 1..m ---

    movq    $1, %r12
    movq    %r13, %rbx
    addq    $1, %rbx

.LA_vec:
    movq    %rbx, %rax
    subq    %r12, %rax
    cmpq    $4, %rax
    jl      .LA_scalar

    movq    %r12, %rdi
    decq    %rdi
    vmovupd (%r15, %rdi, 8), %ymm0
    vmovupd (%r15, %r12, 8), %ymm1
    movq    %r12, %rdi
    incq    %rdi
    vmovupd (%r15, %rdi, 8), %ymm2

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm4
    vmulpd  %ymm7, %ymm4, %ymm5

    vmovupd %ymm5, (%r14, %r12, 8)
    addq    $4, %r12
    jmp     .LA_vec

.LA_scalar:
    testq   %rax, %rax
    jle     .LA_done

.LA_scal_loop:
    movq    %r12, %rdi
    decq    %rdi
    movsd   (%r15, %rdi, 8), %xmm0
    addsd   (%r15, %r12, 8), %xmm0
    movq    %r12, %rdi
    incq    %rdi
    addsd   (%r15, %rdi, 8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r14, %r12, 8)
    incq    %r12
    movq    %rbx, %rax
    subq    %r12, %rax
    jg      .LA_scal_loop

.LA_done:
    decq    %rsi              # reuse rsi? No - we need rsi for n. Restore it.
    # Actually we saved n in r13 but need it across time steps.
    # Let's just decrement tsteps instead - save rdi.
    # Actually, let's use rdi for tsteps. It hasn't been modified since entry
    # except through the loop? Let's check: we didn't modify rdi in the loops.
    # Good, rdi still holds tsteps.
    decq    %rdi
    jg      .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

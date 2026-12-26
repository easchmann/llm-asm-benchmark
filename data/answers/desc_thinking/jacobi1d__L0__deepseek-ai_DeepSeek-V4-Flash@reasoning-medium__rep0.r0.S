    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # r8 = n - 2 (interior count)
    movq %rsi, %r8
    subq $2, %r8

    # r10 = tsteps counter
    movq %rdi, %r10

    # Broadcast 3.0 into ymm5 (used for vector division)
    vbroadcastsd .LC0(%rip), %ymm5

.Louter:
    # ---- Compute B[1..n-2] ----
    movq $1, %r9              # i = 1
    leaq -3(%r8), %r11        # r11 = (n-2) - 3 = m-3
.LB_vec_loop:
    cmpq %r9, %r11
    jl .LB_tail
    vmovupd -8(%rdx,%r9,8), %ymm0   # A[i-1]..A[i+2]
    vmovupd (%rdx,%r9,8), %ymm1     # A[i]..A[i+3]
    vmovupd 8(%rdx,%r9,8), %ymm2    # A[i+1]..A[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9,8)     # B[i]..B[i+3]
    addq $4, %r9
    jmp .LB_vec_loop
.LB_tail:
    cmpq %r9, %r8
    jl .LB_done
.LB_tail_loop:
    movsd -8(%rdx,%r9,8), %xmm0    # A[i-1]
    addsd (%rdx,%r9,8), %xmm0      # + A[i]
    addsd 8(%rdx,%r9,8), %xmm0     # + A[i+1]
    divsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rcx,%r9,8)
    addq $1, %r9
    cmpq %r9, %r8
    jge .LB_tail_loop
.LB_done:

    # ---- Compute A[1..n-2] ----
    movq $1, %r9
    leaq -3(%r8), %r11
.LA_vec_loop:
    cmpq %r9, %r11
    jl .LA_tail
    vmovupd -8(%rcx,%r9,8), %ymm0   # B[i-1]..B[i+2]
    vmovupd (%rcx,%r9,8), %ymm1     # B[i]..B[i+3]
    vmovupd 8(%rcx,%r9,8), %ymm2    # B[i+1]..B[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9,8)     # A[i]..A[i+3]
    addq $4, %r9
    jmp .LA_vec_loop
.LA_tail:
    cmpq %r9, %r8
    jl .LA_done
.LA_tail_loop:
    movsd -8(%rcx,%r9,8), %xmm0    # B[i-1]
    addsd (%rcx,%r9,8), %xmm0      # + B[i]
    addsd 8(%rcx,%r9,8), %xmm0     # + B[i+1]
    divsd .LC0(%rip), %xmm0
    movsd %xmm0, (%rdx,%r9,8)
    addq $1, %r9
    cmpq %r9, %r8
    jge .LA_tail_loop
.LA_done:

    # Next timestep
    decq %r10
    jnz .Louter

    ret
.size jacobi1d, .-jacobi1d

.section .rodata
.LC0:
    .double 3.0

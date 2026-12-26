    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp

    # rdi=tsteps, rsi=n, rdx=A, rcx=B

    movq %rsi, %r8
    subq $2, %r8            # r8 = n-2 (last interior index)

    movq %rdi, %r9          # r9 = tsteps

    cmpq $5, %rsi
    jl  .Lscalar_outer      # n < 5 -> use scalar only

.Ltime_loop:
    # ---- Sweep 1: B[i] = (A[i-1]+A[i]+A[i+1])/3, i = 1 .. n-2 ----
    movq $1, %r10
    movq %rsi, %rax
    subq $5, %rax           # rax = n-5 (last i processed by vector loop)

.Lb_vec:
    cmpq %rax, %r10
    jg .Lb_scalar

    # Load 9 doubles at &A[i-1]: a0..a8 where a_j = A[i-1+j]
    vmovupd -8(%rdx,%r10,8),   %ymm0   # a0,a1,a2,a3
    vmovupd -8+32(%rdx,%r10,8), %ymm1  # a4,a5,a6,a7

    # s[j] = a_j + a_{j+1} + a_{j+2} for j = 0..3
    # Build shifts from ymm0, then blend in a4..a7 from ymm1 where needed.

    # shift1 = [a1,a2,a3,a4]
    vpermq $0xF9, %ymm0, %ymm2     # [a1,a2,a3,a3]
    vpermq $0x00, %ymm1, %ymm3     # [a4,a4,a4,a4]
    vblendpd $0x8, %ymm3, %ymm2, %ymm2   # [a1,a2,a3,a4]

    # shift2 = [a2,a3,a4,a5]
    vpermq $0xFE, %ymm0, %ymm4     # [a2,a3,a3,a3]
    vpermq $0x55, %ymm1, %ymm5     # [a5,a5,a5,a5]
    vblendpd $0x4, %ymm3, %ymm4, %ymm4   # lane2 <- a4
    vblendpd $0x8, %ymm5, %ymm4, %ymm4   # lane3 <- a5

    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmovapd .Lthree(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx,%r10,8)

    addq $4, %r10
    jmp .Lb_vec

.Lb_scalar:
    cmpq %r8, %r10
    jg .La_start
.Lb_scalar_loop:
    movsd -8(%rdx,%r10,8), %xmm0
    addsd (%rdx,%r10,8), %xmm0
    addsd 8(%rdx,%r10,8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rcx,%r10,8)
    incq %r10
    cmpq %r8, %r10
    jle .Lb_scalar_loop

    # ---- Sweep 2: A[i] = (B[i-1]+B[i]+B[i+1])/3, i = 1 .. n-2 ----
.La_start:
    movq $1, %r10

.La_vec:
    cmpq %rax, %r10
    jg .La_scalar

    vmovupd -8(%rcx,%r10,8),   %ymm0
    vmovupd -8+32(%rcx,%r10,8),%ymm1

    vpermq $0xF9, %ymm0, %ymm2
    vpermq $0x00, %ymm1, %ymm3
    vblendpd $0x8, %ymm3, %ymm2, %ymm2

    vpermq $0xFE, %ymm0, %ymm4
    vpermq $0x55, %ymm1, %ymm5
    vblendpd $0x4, %ymm3, %ymm4, %ymm4
    vblendpd $0x8, %ymm5, %ymm4, %ymm4

    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmovapd .Lthree(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx,%r10,8)

    addq $4, %r10
    jmp .La_vec

.La_scalar:
    cmpq %r8, %r10
    jg .La_scalar_done
.La_scalar_loop:
    movsd -8(%rcx,%r10,8), %xmm0
    addsd (%rcx,%r10,8), %xmm0
    addsd 8(%rcx,%r10,8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rdx,%r10,8)
    incq %r10
    cmpq %r8, %r10
    jle .La_scalar_loop
.La_scalar_done:

    decq %r9
    jnz .Ltime_loop
    jmp .Lend

# Pure-scalar path for small n (n < 5)
.Lscalar_outer:
.Lsc_time:
    movq $1, %r10
.Lsc_b:
    cmpq %r8, %r10
    jg .La_sc_start
    movsd -8(%rdx,%r10,8), %xmm0
    addsd (%rdx,%r10,8), %xmm0
    addsd 8(%rdx,%r10,8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rcx,%r10,8)
    incq %r10
    jmp .Lsc_b

.La_sc_start:
    movq $1, %r10
.Lsc_a:
    cmpq %r8, %r10
    jg .Lsc_done
    movsd -8(%rcx,%r10,8), %xmm0
    addsd (%rcx,%r10,8), %xmm0
    addsd 8(%rcx,%r10,8), %xmm0
    divsd .Lthree_scalar(%rip), %xmm0
    movsd %xmm0, (%rdx,%r10,8)
    incq %r10
    jmp .Lsc_a

.Lsc_done:
    decq %r9
    jnz .Lsc_time

.Lend:
    popq %rbp
    ret

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree_scalar:
    .double 3.0

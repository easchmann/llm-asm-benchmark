.section .rodata
.align 16
.LC0_125:
    .quad 0x3fc0000000000000, 0x3fc0000000000000   # 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               # 16-byte stack slot for k_vec_end (keeps 16-byte alignment)

    # Load constant 0.125 into xmm15 (two copies)
    movapd  .LC0_125(%rip), %xmm15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    salq    $1, %rdi                # half-steps = 2 * tsteps
    testq   %rdi, %rdi
    jz      .Lend                   # tsteps >= 1 per spec, but be safe

    # Precompute constants
    movq    %rsi, %r15              # n
    imulq   %rsi, %r15              # n*n
    salq    $3, %r15                # r15 = 8*n*n (bytes per i-plane)

    movq    %rsi, %r11              # n
    subq    $2, %r11                # n-2
    andq    $-2, %r11               # (n-2) & -2 (for step-2 vectorization)
    addq    $1, %r11                # r11 = k_vec_end = 1 + ((n-2) & -2)
    movq    %r11, (%rsp)            # Save k_vec_end to stack slot

.Lhalf_step:
    # i-loop (1 <= i <= n-2)
    movq    $1, %r8                 # i = 1
.Li_loop:
    movq    %rsi, %rax
    decq    %rax                    # n-1
    cmpq    %rax, %r8
    jge     .Li_end

    # rax = src_base + i * plane_stride
    imulq   %r15, %r8, %rax         # rax = i * 8*n*n
    addq    %rdx, %rax              # rax = src + i*plane_stride (points to (i,0,0))

    # First j=1: advance by one j-stride (8*n)
    leaq    (%rax,%rsi,8), %rax     # rax = src + (i*n + 1)*n*8 = &(i,1,0)

    movq    $1, %r9                 # j = 1
.Lj_loop:
    movq    %rsi, %rbx
    decq    %rbx                    # n-1
    cmpq    %rbx, %r9
    jge     .Lj_end

    # Pointer setup for current (i,j)
    # rax = src line (i, j, 0)
    movq    %rax, %rbx
    subq    %r15, %rbx              # rbx = src line (i-1, j, 0)
    movq    %rax, %rbp
    addq    %r15, %rbp              # rbp = src line (i+1, j, 0)
    leaq    -8(%rax,%rsi,8), %r12   # r12 = src line (i, j-1, 0)
    leaq    8(%rax,%rsi,8), %r13    # r13 = src line (i, j+1, 0)
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14              # r14 = dst line (i, j, 0)

    # k-loop
    movq    $1, %r10                # k = 1

    # --- Vector part (2 doubles per iteration) ---
.Lk_vec_loop:
    cmpq    %r11, %r10
    jge     .Lk_scalar_loop

    vmovupd (%rax,%r10,8), %xmm0            # c = A(i,j,k..k+1)
    vaddpd  %xmm0, %xmm0, %xmm3             # xmm3 = 2*c
    vmovupd (%rbp,%r10,8), %xmm1            # A(i+1,j,k..k+1)
    vsubpd  %xmm3, %xmm1, %xmm1             # d_i = A(i+1) - 2c
    vmovupd (%rbx,%r10,8), %xmm2            # A(i-1,j,k..k+1)
    vaddpd  %xmm2, %xmm1, %xmm1             # d_i += A(i-1)
    vmovupd (%r13,%r10,8), %xmm4            # A(i,j+1,k..k+1)
    vsubpd  %xmm3, %xmm4, %xmm4             # d_j = A(i,j+1) - 2c
    vmovupd (%r12,%r10,8), %xmm5            # A(i,j-1,k..k+1)
    vaddpd  %xmm5, %xmm4, %xmm4             # d_j += A(i,j-1)
    vmovupd 8(%rax,%r10,8), %xmm5           # A(i,j,k+1..k+2)
    vsubpd  %xmm3, %xmm5, %xmm5             # d_k = A(i,j,k+1) - 2c
    vmovupd -8(%rax,%r10,8), %xmm2          # A(i,j,k-1..k)
    vaddpd  %xmm2, %xmm5, %xmm5             # d_k += A(i,j,k-1)
    vmulpd  %xmm15, %xmm1, %xmm1            # 0.125 * d_i
    vmulpd  %xmm15, %xmm4, %xmm4            # 0.125 * d_j
    vmulpd  %xmm15, %xmm5, %xmm5            # 0.125 * d_k
    vaddpd  %xmm1, %xmm0, %xmm0             # c + 0.125*d_i
    vaddpd  %xmm4, %xmm0, %xmm0             # + 0.125*d_j
    vaddpd  %xmm5, %xmm0, %xmm0             # + 0.125*d_k
    vmovupd %xmm0, (%r14,%r10,8)            # Store to B(i,j,k..k+1)

    addq    $2, %r10
    jmp     .Lk_vec_loop

    # --- Scalar part (remaining k) ---
.Lk_scalar_loop:
    movq    %rsi, %r11
    decq    %r11                    # r11 = n-1 (scalar loop limit)
    cmpq    %r11, %r10
    jge     .Lk_end

    vmovsd  (%rax,%r10,8), %xmm0            # c
    vaddsd  %xmm0, %xmm0, %xmm4             # xmm4 = 2*c
    vmovsd  (%rbp,%r10,8), %xmm1            # A(i+1)
    vsubsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2            # A(i-1)
    vaddsd  %xmm2, %xmm1, %xmm1             # d_i
    vmovsd  (%r13,%r10,8), %xmm2            # A(i,j+1)
    vsubsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm3            # A(i,j-1)
    vaddsd  %xmm3, %xmm2, %xmm2             # d_j
    vmovsd  8(%rax,%r10,8), %xmm3           # A(i,j,k+1)
    vsubsd  %xmm4, %xmm3, %xmm3
    vmovsd  -8(%rax,%r10,8), %xmm5          # A(i,j,k-1)
    vaddsd  %xmm5, %xmm3, %xmm3             # d_k
    vmulsd  %xmm15, %xmm1, %xmm1            # 0.125 * d_i
    vmulsd  %xmm15, %xmm2, %xmm2            # 0.125 * d_j
    vmulsd  %xmm15, %xmm3, %xmm3            # 0.125 * d_k
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)            # Store to B

    incq    %r10
    jmp     .Lk_scalar_loop

.Lk_end:
    movq    (%rsp), %r11            # Restore k_vec_end for next j

    # Next j
    leaq    (%rax,%rsi,8), %rax     # rax += 8*n
    incq    %r9
    jmp     .Lj_loop

.Lj_end:
    incq    %r8
    jmp     .Li_loop

.Li_end:
    # Swap source and destination pointers for next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step

.Lend:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

.section .rodata
.align 32
const_0_125:
    .double 0.125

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

    # Load constant 0.125 into ymm15 (broadcast)
    vbroadcastsd const_0_125(%rip), %ymm15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-step count = 2 * tsteps
    shlq    $1, %rdi

    # Compute plane stride: r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # Compute vector loop limit: vec_limit = 1 + ((n - 2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    # Store vec_limit on stack (8 bytes below the pushed registers)
    subq    $8, %rsp
    movq    %rax, (%rsp)

    # Half-step loop
.half_step_loop:
    # At start of half-step: source in rdx, destination in rcx
    # Compute 8*n in r10, n_minus_1 = n-1 in r11
    leaq    (%rsi,%rsi,3), %r10       # r10 = n*4, then shl? Actually 8*n = n*8.
    shlq    $1, %r10                  # r10 = 8*n (since n*4*2 = 8*n)
    movq    %rsi, %r11
    decq    %r11                      # r11 = n-1

    # i loop (1 <= i <= n-2)
    movq    $1, %r8
.i_loop:
    cmpq    %r11, %r8
    jge     .i_loop_end

    # j loop (1 <= j <= n-2)
    movq    $1, %r9
.j_loop:
    cmpq    %r11, %r9
    jge     .j_loop_end

    # Compute source line pointer for (i,j,0): rax = rdx + i*r15 + j*8*n
    movq    %r8, %rax
    imulq   %r15, %rax                # rax = i * plane_stride
    addq    %rdx, %rax                # rax = source + i*plane_stride
    movq    %r9, %rbx                 # use rbx as temporary for j*8*n
    imulq   %r10, %rbx                # rbx = j * 8*n
    addq    %rbx, %rax                # rax = source line (i,j,0)

    # Destination line pointer: r14 = rcx + i*r15 + j*8*n
    movq    %r8, %r14
    imulq   %r15, %r14
    addq    %rcx, %r14
    addq    %rbx, %r14                # r14 = dest line (i,j,0)

    # i-1 line: rbx = rax - r15
    movq    %rax, %rbx
    subq    %r15, %rbx
    # i+1 line: rbp = rax + r15
    movq    %rax, %rbp
    addq    %r15, %rbp
    # j-1 line: r12 = rax - 8*n (r10 holds 8*n)
    movq    %rax, %r12
    subq    %r10, %r12
    # j+1 line: r13 = rax + 8*n
    movq    %rax, %r13
    addq    %r10, %r13

    # k loop: vectorized part (4 doubles per iteration)
    # Load vec_limit from stack into r11
    movq    (%rsp), %r11
    movq    $1, %r10                  # k = 1
.vector_loop:
    cmpq    %r11, %r10
    jge     .vector_loop_end

    # Load center values (4 doubles) from rax + 8*k
    vmovupd (%rax,%r10,8), %ymm0      # ymm0 = c

    # d_i = (i+1 line) - 2*c + (i-1 line)
    vmovupd (%rbp,%r10,8), %ymm1      # line i+1
    vmovupd (%rbx,%r10,8), %ymm2      # line i-1
    vaddpd  %ymm0, %ymm0, %ymm3       # 2*c
    vsubpd  %ymm3, %ymm1, %ymm1       # (i+1) - 2c
    vaddpd  %ymm2, %ymm1, %ymm1       # d_i

    # d_j = (j+1 line) - 2*c + (j-1 line)
    vmovupd (%r13,%r10,8), %ymm2      # line j+1
    vmovupd (%r12,%r10,8), %ymm3      # line j-1
    vsubpd  %ymm0, %ymm2, %ymm2       # (j+1) - c? Wait, we need 2*c again.
    # Better: reuse 2*c from ymm3? But ymm3 holds j-1 line now.
    # We have 2*c in ymm3? No, we overwrote ymm3. Let's recompute 2*c or keep it.
    # We'll keep 2*c in a register. Let's use ymm4 for 2*c.
    vaddpd  %ymm0, %ymm0, %ymm4       # ymm4 = 2*c
    vsubpd  %ymm4, %ymm2, %ymm2       # (j+1) - 2c
    vaddpd  %ymm3, %ymm2, %ymm2       # d_j

    # d_k = (k+1) - 2*c + (k-1)
    # k+1 is at rax + 8*k + 8 = rax + 8*(k+1)
    # k-1 is at rax + 8*k - 8 = rax + 8*(k-1)
    vmovupd 8(%rax,%r10,8), %ymm3     # k+1
    vmovupd -8(%rax,%r10,8), %ymm5    # k-1
    vsubpd  %ymm4, %ymm3, %ymm3       # (k+1) - 2c
    vaddpd  %ymm5, %ymm3, %ymm3       # d_k

    # Sum differences: d_i + d_j + d_k
    vaddpd  %ymm1, %ymm2, %ymm1       # d_i + d_j
    vaddpd  %ymm3, %ymm1, %ymm1       # + d_k

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm1, %ymm1

    # Result = c + 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm1

    # Store to destination
    vmovupd %ymm1, (%r14,%r10,8)

    # Increment k by 4
    addq    $4, %r10
    jmp     .vector_loop

.vector_loop_end:
    # Scalar loop for remaining k (k < n-1)
    # n_minus_1 is in r11? No, r11 holds vec_limit now. We need n-1.
    # Compute n-1 in r11
    movq    %rsi, %r11
    decq    %r11
.scalar_loop:
    cmpq    %r11, %r10
    jge     .scalar_loop_end

    # Scalar computation for one k
    # c = rax[8*k]
    vmovsd  (%rax,%r10,8), %xmm0
    # d_i
    vmovsd  (%rbp,%r10,8), %xmm1
    vmovsd  (%rbx,%r10,8), %xmm2
    vaddsd  %xmm0, %xmm0, %xmm3       # 2*c
    vsubsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    # d_j
    vmovsd  (%r13,%r10,8), %xmm2
    vmovsd  (%r12,%r10,8), %xmm3
    vsubsd  %xmm0, %xmm0, %xmm4       # xmm4 = 2*c? Actually we need 2*c again.
    # Let's recompute 2*c in xmm4
    vaddsd  %xmm0, %xmm0, %xmm4
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    # d_k
    vmovsd  8(%rax,%r10,8), %xmm3
    vmovsd  -8(%rax,%r10,8), %xmm5
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    # sum
    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    # multiply by 0.125
    vmulsd  %xmm15, %xmm1, %xmm1      # xmm15 holds 0.125 in low 64 bits
    # result
    vaddsd  %xmm0, %xmm1, %xmm1
    # store
    vmovsd  %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .scalar_loop

.scalar_loop_end:
    # Next j
    incq    %r9
    jmp     .j_loop

.j_loop_end:
    # Next i
    incq    %r8
    jmp     .i_loop

.i_loop_end:
    # Swap source and destination for next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .half_step_loop

    # Epilogue
    addq    $8, %rsp                  # remove vec_limit stack slot
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

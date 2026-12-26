.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A base
    movq    %rcx, %r14        # B base

    # Compute row stride = n * 8
    movq    %r12, %r15
    shlq    $3, %r15          # r15 = n * 8

    # Load constant 0.2 into ymm6 (broadcast to all 4 lanes)
    vmovsd  const_0_2(%rip), %xmm6
    vbroadcastsd %xmm6, %ymm6

    # Initialize source/destination pointers for first pass: src=A, dst=B
    movq    %r13, %rsi        # src base
    movq    %r14, %rdi        # dst base

    # Outer loop over tsteps
    testq   %rbx, %rbx
    jle     .Lend_tsteps

.Ltstep_loop:
    # Two passes per time step
    movq    $2, %rcx          # pass counter

.Lpass_loop:
    # Loop over interior rows i = 1 .. n-2
    movq    $1, %r10          # i = 1

.Lrow_loop:
    # Check if i <= n-2
    leaq    -2(%r12), %rax    # rax = n-2
    cmpq    %rax, %r10
    jg      .Lpass_done       # if i > n-2, exit row loop

    # Compute row pointers
    # offset = i * stride
    movq    %r10, %rax
    imulq   %r15, %rax        # rax = i * stride
    leaq    (%rsi, %rax), %rdx     # rdx = src_i
    leaq    (%rdi, %rax), %rbp     # rbp = dst_i

    # src_up = src_i - stride
    movq    %rdx, %r11
    subq    %r15, %r11
    # src_down = src_i + stride
    movq    %rdx, %r8
    addq    %r15, %r8

    # Inner loop over columns j = 1 .. n-2
    movq    $1, %r9           # j = 1

    # Vector loop limit: n-5
    leaq    -5(%r12), %rax    # rax = n-5
    cmpq    %rax, %r9
    jg      .Lscalar_loop     # if 1 > n-5, skip vector loop

.Lvector_loop:
    # Load 5 vectors using scaled index (j in r9, scale 8)
    vmovupd (%rdx, %r9, 8), %ymm0            # center
    vmovupd -8(%rdx, %r9, 8), %ymm1          # left
    vmovupd 8(%rdx, %r9, 8), %ymm2           # right
    vmovupd (%r11, %r9, 8), %ymm3            # up
    vmovupd (%r8, %r9, 8), %ymm4             # down

    # Sum: center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store result
    vmovupd %ymm5, (%rbp, %r9, 8)

    # Next vector (j += 4)
    addq    $4, %r9
    cmpq    %rax, %r9       # compare j with n-5
    jle     .Lvector_loop

.Lscalar_loop:
    # Scalar remainder: process j while j <= n-2
    leaq    -2(%r12), %rax    # rax = n-2
    cmpq    %rax, %r9
    jg      .Lrow_done

.Lscalar_body:
    # Load scalars using scaled index
    vmovsd  (%rdx, %r9, 8), %xmm0            # center
    vmovsd  -8(%rdx, %r9, 8), %xmm1          # left
    vmovsd  8(%rdx, %r9, 8), %xmm2           # right
    vmovsd  (%r11, %r9, 8), %xmm3            # up
    vmovsd  (%r8, %r9, 8), %xmm4             # down

    # Sum
    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    # Multiply by 0.2 (xmm6 holds 0.2 in low lane)
    vmulsd  %xmm6, %xmm5, %xmm5

    # Store
    vmovsd  %xmm5, (%rbp, %r9, 8)

    incq    %r9
    cmpq    %rax, %r9
    jle     .Lscalar_body

.Lrow_done:
    # Next row
    incq    %r10
    jmp     .Lrow_loop

.Lpass_done:
    # Swap source and destination for next pass
    xchgq   %rsi, %rdi
    decq    %rcx
    jnz     .Lpass_loop

    # Next time step
    decq    %rbx
    jnz     .Ltstep_loop

.Lend_tsteps:
    # Epilogue
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

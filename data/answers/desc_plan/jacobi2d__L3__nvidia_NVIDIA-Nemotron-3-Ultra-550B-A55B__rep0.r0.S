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

    # Compute n-2 (last interior index)
    movq    %r12, %r11
    subq    $2, %r11          # r11 = n-2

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
    movq    $2, %rcx          # pass counter (rcx)

.Lpass_loop:
    # Loop over interior rows i = 1 .. n-2
    movq    $1, %r8           # i = 1
    cmpq    %r11, %r8
    jg      .Lpass_done       # no interior rows (n<3, not possible per spec)

.Lrow_loop:
    # Compute row pointers for current i
    # src_i   = rsi + i * r15
    # src_im1 = src_i - r15
    # src_ip1 = src_i + r15
    # dst_i   = rdi + i * r15
    movq    %r8, %rax
    imulq   %r15, %rax        # rax = i * stride

    leaq    (%rsi,%rax), %rdx     # rdx = src_i
    leaq    (%rdi,%rax), %rbp     # rbp = dst_i

    # Prepare inner loop: j from 1 to n-2
    movq    $1, %r9           # j = 1

    # Vector loop limit: n-5 = (n-2) - 3
    movq    %r11, %r10
    subq    $3, %r10          # r10 = n-5
    cmpq    %r9, %r10
    jl      .Lscalar_loop     # skip vector loop if n-5 < 1

.Lvector_loop:
    # Column byte offset = j * 8
    movq    %r9, %rax
    shlq    $3, %rax          # rax = j * 8

    # Load 5 vectors (center, left, right, up, down)
    vmovupd (%rdx,%rax), %ymm0            # center
    vmovupd -8(%rdx,%rax), %ymm1          # left
    vmovupd 8(%rdx,%rax), %ymm2           # right
    vmovupd -%r15(%rdx,%rax), %ymm3       # up (src_i - stride)
    vmovupd %r15(%rdx,%rax), %ymm4        # down (src_i + stride)

    # Sum: center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store result
    vmovupd %ymm5, (%rbp,%rax)

    # Next vector (j += 4)
    addq    $4, %r9
    cmpq    %r9, %r10
    jge     .Lvector_loop

.Lscalar_loop:
    # Scalar remainder: process j while j <= n-2
    cmpq    %r9, %r11
    jl      .Lrow_done

.Lscalar_body:
    # Column byte offset = j * 8
    movq    %r9, %rax
    shlq    $3, %rax          # rax = j * 8

    # Load scalars
    vmovsd  (%rdx,%rax), %xmm0            # center
    vmovsd  -8(%rdx,%rax), %xmm1          # left
    vmovsd  8(%rdx,%rax), %xmm2           # right
    vmovsd  -%r15(%rdx,%rax), %xmm3       # up
    vmovsd  %r15(%rdx,%rax), %xmm4        # down

    # Sum
    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    # Multiply by 0.2 (xmm6 holds 0.2 in low lane)
    vmulsd  %xmm6, %xmm5, %xmm5

    # Store
    vmovsd  %xmm5, (%rbp,%rax)

    incq    %r9
    cmpq    %r9, %r11
    jge     .Lscalar_body

.Lrow_done:
    # Next row
    incq    %r8
    cmpq    %r8, %r11
    jge     .Lrow_loop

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

.section .rodata
.align 16
.LC0:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r13          # tsteps counter
    movq    %rsi, %r12          # n
    movq    %rdx, %r14          # base pointer for A (src_base initially)
    movq    %rcx, %r15          # base pointer for B (dst_base initially)

    # Precompute row stride in bytes: n * 8
    movq    %r12, %rbx
    shlq    $3, %rbx            # rbx = n * 8 (row_stride)

    # Precompute n-5 for vector loop limit
    movq    %r12, %rbp
    subq    $5, %rbp            # rbp = n-5

    # Broadcast 0.2 to ymm0 (4 doubles)
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.L_tsteps_loop:
    # Two half-steps per tstep
    movl    $2, %ecx            # half-step counter

.L_half_step_loop:
    # Compute n-1 for loop limits (i and j go up to n-2)
    movq    %r12, %rsi
    decq    %rsi                # rsi = n-1

    # Set up row pointers for i=1:
    # src_im1 = src_base (row 0)
    # src_i   = src_base + row_stride (row 1)
    # src_ip1 = src_base + 2*row_stride (row 2)
    # dst_i   = dst_base + row_stride (row 1)
    movq    %r14, %r8           # src_im1
    leaq    (%r14,%rbx), %r9    # src_i
    leaq    (%r14,%rbx,2), %r10 # src_ip1
    leaq    (%r15,%rbx), %r11   # dst_i

    # i loop: i from 1 to n-2 inclusive
    movl    $1, %edi            # i = 1 (use rdi as i counter)

.L_i_loop:
    # Vectorized j loop: j from 1 to n-5 step 4
    movl    $1, %edx            # j = 1

    # While loop: check condition before first iteration
    jmp     .L_vector_check

.L_vector_loop:
    # Load 5 vectors for stencil:
    # left neighbor:   src_i[j-1 .. j+2]
    # center:          src_i[j   .. j+3]
    # right neighbor:  src_i[j+1 .. j+4]
    # top neighbor:    src_im1[j .. j+3]
    # bottom neighbor: src_ip1[j .. j+3]
    vmovupd -8(%r9,%rdx,8), %ymm1
    vmovupd (%r9,%rdx,8), %ymm2
    vmovupd 8(%r9,%rdx,8), %ymm3
    vmovupd (%r8,%rdx,8), %ymm4
    vmovupd (%r10,%rdx,8), %ymm5

    # Sum: center + left + right + top + bottom
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2

    # Multiply by 0.2
    vmulpd  %ymm0, %ymm2, %ymm2

    # Store to dst_i[j .. j+3]
    vmovupd %ymm2, (%r11,%rdx,8)

    addq    $4, %rdx            # j += 4

.L_vector_check:
    cmpq    %rbp, %rdx          # compare with n-5
    jle     .L_vector_loop

    # Scalar epilogue for remaining j (up to n-2)
    # n-1 = (n-5) + 4 = rbp + 4
    leaq    4(%rbp), %rax       # rax = n-1

.L_scalar_loop:
    cmpq    %rax, %rdx
    jge     .L_scalar_end

    # Load scalars
    vmovsd  -8(%r9,%rdx,8), %xmm1
    vmovsd  (%r9,%rdx,8), %xmm2
    vmovsd  8(%r9,%rdx,8), %xmm3
    vmovsd  (%r8,%rdx,8), %xmm4
    vmovsd  (%r10,%rdx,8), %xmm5

    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)

    incq    %rdx
    jmp     .L_scalar_loop

.L_scalar_end:
    # Advance row pointers for next i
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r11

    incq    %rdi                # i++
    cmpq    %rsi, %rdi          # compare with n-1
    jl      .L_i_loop

    # Swap src_base and dst_base for next half-step
    xchgq   %r14, %r15

    decq    %rcx                # half-step counter
    jnz     .L_half_step_loop

    decq    %r13                # tsteps counter
    jnz     .L_tsteps_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

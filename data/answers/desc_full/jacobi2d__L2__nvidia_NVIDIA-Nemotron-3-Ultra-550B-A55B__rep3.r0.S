.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rbx            # tsteps counter
    movq    %rsi, %rbp            # n
    movq    %rdx, %r12            # A base pointer
    movq    %rcx, %r13            # B base pointer

    # Row stride in bytes = n * 8
    movq    %rsi, %r14
    salq    $3, %r14              # r14 = n * 8

    # n-2 (max interior index)
    movq    %rsi, %r15
    subq    $2, %r15              # r15 = n-2

    # Broadcast constants
    vbroadcastsd .LC0(%rip), %ymm15   # 0.2 in ymm15 (vector)
    vmovsd       .LC0(%rip), %xmm14   # 0.2 in xmm14 (scalar)

    # Check if tsteps > 0
    testq   %rbx, %rbx
    jle     .Lend

.Ltsteps_loop:
    # First sub-step: compute B from A (src = A, dst = B)
    movq    %r12, %rsi
    movq    %r13, %rdi
    pushq   $1f
    jmp     .Lkernel
1:
    # Second sub-step: compute A from B (src = B, dst = A)
    movq    %r13, %rsi
    movq    %r12, %rdi
    pushq   $2f
    jmp     .Lkernel
2:
    decq    %rbx
    jnz     .Ltsteps_loop

.Lend:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Kernel: computes one Jacobi sub-step (5-point stencil)
# Inputs:
#   rsi = src base pointer
#   rdi = dst base pointer
#   rbp = n
#   r14 = row_stride (n*8)
#   r15 = n-2
#   ymm15 = 0.2 (vector)
#   xmm14 = 0.2 (scalar)
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0, xmm0, xmm1
.Lkernel:
    # Initialize row pointers for i=1 (interior starts at row 1)
    leaq    8(%rsi), %r8            # src_prev (row 0)
    leaq    8(%rsi,%r14), %r9       # src_curr (row 1)
    leaq    8(%rsi,%r14,2), %r10    # src_next (row 2)
    leaq    8(%rdi,%r14), %r11      # dst_curr (row 1)

    movq    $1, %rax                # i = 1

.Li_loop:
    # Vector loop limit: j <= n-5
    movq    %r15, %rcx
    subq    $3, %rcx                # rcx = n-5
    movq    $1, %rdx                # j = 1
    cmpq    %rcx, %rdx
    jg      .Lscalar_loop           # skip vector loop if n-5 < 1

.Lvec_loop:
    # Load center, left, right, up, down and compute
    vmovupd -8(%r9, %rdx, 8), %ymm0         # center
    vaddpd  -16(%r9, %rdx, 8), %ymm0, %ymm0 # + left
    vaddpd  (%r9, %rdx, 8), %ymm0, %ymm0    # + right
    vaddpd  -8(%r8, %rdx, 8), %ymm0, %ymm0  # + up
    vaddpd  -8(%r10, %rdx, 8), %ymm0, %ymm0 # + down
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, -8(%r11, %rdx, 8)        # store to dst

    addq    $4, %rdx                # j += 4
    cmpq    %rcx, %rdx
    jle     .Lvec_loop

.Lscalar_loop:
    # Scalar loop for remaining columns (j from current to n-2)
    cmpq    %r15, %rdx
    jg      .Lrow_done

.Lscalar_loop_body:
    vmovsd  -8(%r9, %rdx, 8), %xmm0         # center
    vaddsd  -16(%r9, %rdx, 8), %xmm0, %xmm0 # + left
    vaddsd  (%r9, %rdx, 8), %xmm0, %xmm0    # + right
    vaddsd  -8(%r8, %rdx, 8), %xmm0, %xmm0  # + up
    vaddsd  -8(%r10, %rdx, 8), %xmm0, %xmm0 # + down
    vmulsd  %xmm14, %xmm0, %xmm0            # * 0.2
    vmovsd  %xmm0, -8(%r11, %rdx, 8)        # store

    incq    %rdx
    cmpq    %r15, %rdx
    jle     .Lscalar_loop_body

.Lrow_done:
    # Advance to next row
    addq    %r14, %r8
    addq    %r14, %r9
    addq    %r14, %r10
    addq    %r14, %r11

    incq    %rax                # i++
    cmpq    %r15, %rax
    jle     .Li_loop

    # Return to caller (address on stack)
    popq    %rax
    jmp     %rax

.size jacobi2d, .-jacobi2d

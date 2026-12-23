.section .rodata
.align 32
c_0_125:
    .quad 0x3fb0000000000000, 0x3fb0000000000000, 0x3fb0000000000000, 0x3fb0000000000000
c_0_25:
    .quad 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp              # Stack space for strides, limits, base pointers (16-byte aligned)

    # Save arguments to callee-saved registers
    movq    %rdi, %r15             # tsteps
    movq    %rsi, %r14             # n
    movq    %rdx, %r12             # A
    movq    %rcx, %r13             # B

    # Precompute strides and limits
    movq    %r14, %rax
    imulq   %r14, %rax             # n*n
    leaq    (%r14,%r14,8), %r8     # n*9? No. stride_j = n*8. leaq (,%r14,8), %r8
    leaq    (,%r14,8), %r8         # stride_j = n * 8
    leaq    (,%rax,8), %r9         # stride_i = n*n * 8
    movq    %r8, -8(%rbp)          # save stride_j
    movq    %r9, -16(%rbp)         # save stride_i
    movq    %r14, -24(%rbp)
    subq    $2, -24(%rbp)          # n_minus_2 = n - 2

    # Load constants into YMM0 (0.125), YMM1 (0.25)
    vmovapd c_0_125(%rip), %ymm0
    vmovapd c_0_25(%rip), %ymm1

    # Main time-step loop
    xorq    %rbx, %rbx             # tstep = 0
.L_tstep_loop:
    cmpq    %r15, %rbx
    jge     .L_end_tstep

    # Determine source and destination bases for this step
    # Even steps: src=A(%r12), dst=B(%r13). Odd steps: src=B, dst=A.
    movq    %r12, %r10             # assume src = A
    movq    %r13, %r11             # assume dst = B
    testq   $1, %rbx
    cmovneq %r13, %r10             # if odd, src = B
    cmovneq %r12, %r11             # if odd, dst = A
    # Save bases for inner loops
    movq    %r10, -32(%rbp)        # src_base
    movq    %r11, -40(%rbp)        # dst_base

    # Loop i = 1 .. n-2
    movq    $1, %rsi               # i
.L_i_loop:
    cmpq    -24(%rbp), %rsi
    jg      .L_end_i_loop

    # Loop j = 1 .. n-2
    movq    $1, %rdi               # j
.L_j_loop:
    cmpq    -24(%rbp), %rdi
    jg      .L_end_j_loop

    # Compute base pointers for this (i,j) interior line
    # src_ij = src_base + i*stride_i + j*stride_j
    # dst_ij = dst_base + i*stride_i + j*stride_j
    movq    -32(%rbp), %rax        # src_base
    movq    -40(%rbp), %rcx        # dst_base

    movq    %rsi, %rdx             # i
    imulq   -16(%rbp), %rdx        # i * stride_i
    addq    %rdx, %rax
    addq    %rdx, %rcx

    movq    %rdi, %rdx             # j
    imulq   -8(%rbp), %rdx         # j * stride_j
    addq    %rdx, %rax             # %rax = src_ij
    addq    %rdx, %rcx             # %rcx = dst_ij

    # Pointers for k=1 (first interior point)
    leaq    8(%rax), %r8           # center_ptr (src_ij + 8)
    leaq    8(%rcx), %r9           # dst_ptr    (dst_ij + 8)

    # Load strides for neighbor offsets
    movq    -16(%rbp), %rax        # stride_i
    movq    -8(%rbp), %rdx         # stride_j

    # Precompute up_ptr and front_ptr (require subtraction)
    leaq    (%r8,%rax), %r10       # down_ptr = center + stride_i (temp in r10)
    leaq    (%r8,%rdx), %r11       # back_ptr = center + stride_j (temp in r11)
    leaq    -8(%r8), %rax          # left_ptr = center - 8 (reuse rax)
    leaq    8(%r8), %rdx           # right_ptr = center + 8 (reuse rdx)
    # Now we need up and front. Use r10, r11 for up, front.
    leaq    (%r8), %r10
    subq    -16(%rbp), %r10        # up_ptr = center - stride_i
    leaq    (%r8), %r11
    subq    -8(%rbp), %r11         # front_ptr = center - stride_j
    # Down is in %r10? No, overwritten. Recompute down/back in loop using center+stride.
    # Actually, keep strides in registers. We have stride_i in -16(%rbp), stride_j in -8(%rbp).
    # Registers now:
    # %r8: center_ptr, %r9: dst_ptr
    # %r10: up_ptr, %r11: front_ptr
    # %rax: left_ptr, %rdx: right_ptr
    # Strides in memory. We'll reload strides for down/back in loop or keep in regs.
    # Free regs: none. Reload strides in loop.

    # Vector loop count = (n-2) / 4
    movq    -24(%rbp), %rcx        # n-2
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .L_remainder_loop

.L_vec_loop:
    # Load 7 vectors: center, left, right, up, down, front, back
    vmovupd (%r8), %ymm2                   # center
    vmovupd (%rax), %ymm3                  # left
    vmovupd (%rdx), %ymm4                  # right
    vmovupd (%r10), %ymm5                  # up
    # down = center + stride_i
    vmovupd -16(%rbp,%r8), %ymm6           # down (base + index)
    # front in %r11
    vmovupd (%r11), %ymm7                  # front
    # back = center + stride_j
    vmovupd -8(%rbp,%r8), %ymm8            # back (base + index)

    # Sum neighbors: left+right+up+down+front+back
    vaddpd  %ymm4, %ymm3, %ymm3            # left+right
    vaddpd  %ymm6, %ymm5, %ymm5            # up+down
    vaddpd  %ymm8, %ymm7, %ymm7            # front+back
    vaddpd  %ymm5, %ymm3, %ymm3            # +up+down
    vaddpd  %ymm7, %ymm3, %ymm3            # +front+back = sum6

    # 0.125 * sum6
    vmulpd  %ymm0, %ymm3, %ymm3
    # 0.25 * center
    vmulpd  %ymm1, %ymm2, %ymm2
    # result
    vaddpd  %ymm3, %ymm2, %ymm2

    # Store
    vmovupd %ymm2, (%r9)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %r10
    addq    $32, %r11

    decq    %rcx
    jnz     .L_vec_loop

.L_remainder_loop:
    # Scalar remainder: (n-2) % 4 elements
    movq    -24(%rbp), %rcx        # n-2
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_end_j_loop_body

.L_scalar_loop:
    vmovsd  (%r8), %xmm2           # center
    vmovsd  (%rax), %xmm3          # left
    vmovsd  (%rdx), %xmm4          # right
    vmovsd  (%r10), %xmm5          # up
    vmovsd  -16(%rbp,%r8), %xmm6   # down
    vmovsd  (%r11), %xmm7          # front
    vmovsd  -8(%rbp,%r8), %xmm8    # back

    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3

    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  %xmm2, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %r10
    addq    $8, %r11

    decq    %rcx
    jnz     .L_scalar_loop

.L_end_j_loop_body:
    incq    %rdi
    jmp     .L_j_loop

.L_end_j_loop:
    incq    %rsi
    jmp     .L_i_loop

.L_end_i_loop:
    incq    %rbx
    jmp     .L_tstep_loop

.L_end_tstep:
    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d

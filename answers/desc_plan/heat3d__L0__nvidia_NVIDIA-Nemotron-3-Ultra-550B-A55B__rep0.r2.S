.section .rodata
.align 16
.LC0: .double 0.125
.LC1: .double 6.0

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and allocate stack
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp                # 16-byte aligned: 6*8=48, +64=112

    # ------------------------------------------------------------
    # Argument copy (System V: RDI, RSI, RDX, RCX)
    # ------------------------------------------------------------
    movq    48(%rsp), %rax           # tsteps (from stack? No, args in registers)
    # Actually args are in registers: RDI=tsteps, RSI=n, RDX=A, RCX=B
    movq    %rdi, 48(%rsp)           # store tsteps at slot 48
    movq    %rsi, %rbp               # n in RBP (callee-saved)
    movq    %rdx, %r12               # A base in R12
    movq    %rcx, %r13               # B base in R13

    # ------------------------------------------------------------
    # Precompute strides and loop constants
    # ------------------------------------------------------------
    # stride_j = n * 8
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r15               # R15 = stride_j

    # stride_i = n * n * 8
    movq    %rbp, %rax
    imulq   %rbp, %rax               # n*n
    shlq    $3, %rax
    movq    %rax, %r14               # R14 = stride_i

    # k_end = 8 + ((n-2)/4) * 32
    movq    %rbp, %rax
    subq    $2, %rax                 # n-2
    movq    %rax, %rcx
    shrq    $2, %rcx                 # (n-2)/4
    shlq    $5, %rcx                 # *32
    addq    $8, %rcx
    movq    %rcx, 0(%rsp)            # slot 0: k_end

    # k_rem = (n-2) % 4
    andq    $3, %rax
    movq    %rax, 8(%rsp)            # slot 8: k_rem

    # n_minus_1 = n - 1
    movq    %rbp, %rax
    subq    $1, %rax
    movq    %rax, 40(%rsp)           # slot 40: n_minus_1

    # Load constants into YMM0 (0.125), YMM1 (6.0)
    vbroadcastsd .LC0(%rip), %ymm0
    vbroadcastsd .LC1(%rip), %ymm1

    # ------------------------------------------------------------
    # Outer time-step loop
    # ------------------------------------------------------------
.tsteps_loop:
    movq    48(%rsp), %rax           # load tsteps
    testq   %rax, %rax
    jz      .done
    decq    %rax
    movq    %rax, 48(%rsp)           # store decremented tsteps

    # Two phases per time step: phase 0 (A->B), phase 1 (B->A)
    movl    $2, %r11d                # R11 = phase counter

.phase_loop:
    # --------------------------------------------------------
    # Phase body: src in R12, dst in R13
    # --------------------------------------------------------
    # Initialize running base pointers for i=1
    # center_base_i = src + stride_i
    movq    %r12, %rax
    addq    %r14, %rax
    movq    %rax, 16(%rsp)           # slot 16: center_base_i

    # dst_base_i = dst + stride_i
    movq    %r13, %rax
    addq    %r14, %rax
    movq    %rax, 24(%rsp)           # slot 24: dst_base_i

    # i-loop (RBX = i counter)
    movq    $1, %rbx                 # i = 1

.i_loop:
    # Load center_base_i, dst_base_i
    movq    16(%rsp), %rax           # center_base_i
    movq    24(%rsp), %r9            # dst_base_i

    # Initialize center_plane = center_base_i + stride_j (j=1)
    addq    %r15, %rax               # center_plane
    addq    %r15, %r9                # dst_plane

    # j-loop (R10 = j counter)
    movq    $1, %r10                 # j = 1

.j_loop:
    # ----------------------------------------------------
    # Compute neighbor plane bases for current (i,j)
    # RAX = center_plane, R9 = dst_plane
    # ----------------------------------------------------
    movq    %rax, %rcx               # ip1 = center + stride_i
    addq    %r14, %rcx
    movq    %rax, %rdx               # im1 = center - stride_i
    subq    %r14, %rdx
    movq    %rax, %rsi               # jp1 = center + stride_j
    addq    %r15, %rsi
    movq    %rax, %rdi               # jm1 = center - stride_j
    subq    %r15, %rdi
    # Now: RAX=center, RCX=ip1, RDX=im1, RSI=jp1, RDI=jm1, R9=dst

    # Save j counter (R10) to stack slot 32, load k_end to R10
    movq    %r10, 32(%rsp)           # save j counter
    movq    0(%rsp), %r10            # R10 = k_end

    # Vector loop (R8 = k_ptr)
    movq    $8, %r8                  # k_ptr = 8 (k=1)

    .p2align 4
.vector_loop:
    cmpq    %r10, %r8
    jge     .vector_done

    # YMM4 = sum of 6 neighbors
    vxorpd  %ymm4, %ymm4, %ymm4

    # center
    vmovupd (%rax,%r8), %ymm3

    # k+1
    vmovupd 8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # k-1
    vmovupd -8(%rax,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i+1
    vmovupd (%rcx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # i-1
    vmovupd (%rdx,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j+1
    vmovupd (%rsi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # j-1
    vmovupd (%rdi,%r8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # sum_neighbors - 6*center
    vmulpd  %ymm1, %ymm3, %ymm5      # 6*center
    vsubpd  %ymm5, %ymm4, %ymm4      # sum - 6*center

    # * 0.125
    vmulpd  %ymm0, %ymm4, %ymm4

    # + center
    vaddpd  %ymm3, %ymm4, %ymm4

    # Store
    vmovupd %ymm4, (%r9,%r8)

    addq    $32, %r8                 # next 4 doubles
    jmp     .vector_loop

.vector_done:
    # Scalar remainder loop
    movq    8(%rsp), %r10            # R10 = k_rem
    testq   %r10, %r10
    jz      .scalar_done

    .p2align 4
.scalar_loop:
    # Clear accumulator
    vxorpd  %xmm4, %xmm4, %xmm4

    # center
    vmovsd  (%rax,%r8), %xmm3

    # k+1
    vmovsd  8(%rax,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # k-1
    vmovsd  -8(%rax,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i+1
    vmovsd  (%rcx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # i-1
    vmovsd  (%rdx,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j+1
    vmovsd  (%rsi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # j-1
    vmovsd  (%rdi,%r8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # Compute
    vmulsd  %xmm1, %xmm3, %xmm5      # 6*center
    vsubsd  %xmm5, %xmm4, %xmm4      # sum - 6*center
    vmulsd  %xmm0, %xmm4, %xmm4      # *0.125
    vaddsd  %xmm3, %xmm4, %xmm4      # +center

    # Store
    vmovsd  %xmm4, (%r9,%r8)

    addq    $8, %r8                  # next double
    decq    %r10
    jnz     .scalar_loop

.scalar_done:
    # Restore j counter
    movq    32(%rsp), %r10

    # ----------------------------------------------------
    # j-loop increment
    # ----------------------------------------------------
    addq    %r15, %rax               # center_plane += stride_j
    addq    %r15, %r9                # dst_plane += stride_j
    incq    %r10                     # j++
    # Compare j with n-1 (slot 40)
    movq    40(%rsp), %r8            # use R8 as temporary for limit
    cmpq    %r8, %r10
    jl      .j_loop

    # ----------------------------------------------------
    # i-loop increment
    # ----------------------------------------------------
    # Update center_base_i and dst_base_i
    movq    16(%rsp), %rax
    addq    %r14, %rax
    movq    %rax, 16(%rsp)
    movq    24(%rsp), %rax
    addq    %r14, %rax
    movq    %rax, 24(%rsp)

    incq    %rbx                     # i++
    movq    40(%rsp), %rax           # n-1
    cmpq    %rax, %rbx
    jl      .i_loop

    # --------------------------------------------------------
    # End of phase: swap src and dst (R12 <-> R13)
    # --------------------------------------------------------
    xchgq   %r12, %r13
    decq    %r11
    jnz     .phase_loop

    jmp     .tsteps_loop

.done:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

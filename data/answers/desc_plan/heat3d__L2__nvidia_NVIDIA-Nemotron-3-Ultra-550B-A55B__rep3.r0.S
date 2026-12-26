.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp            # Local storage (16-byte aligned)

    # Load constants into YMM8 (0.125) and YMM9 (0.25)
    vmovupd c_0_125(%rip), %ymm8
    vmovupd c_0_25(%rip),  %ymm9

    # Arguments: RDI=tsteps, RSI=n, RDX=A, RCX=B
    movq    %rsi, %r12           # R12 = n
    movq    %rdi, %rbx
    shlq    $1, %rbx             # RBX = 2 * tsteps (total updates)

    # Precompute strides
    movq    %r12, %r13
    shlq    $3, %r13             # R13 = stride_j = n * 8
    imulq   %r13, %r12, %r14     # R14 = stride_i = n * stride_j

    # Save initial arrays to stack slots
    movq    %rdx, 40(%rsp)       # src_save (A)
    movq    %rcx, 48(%rsp)       # dst_save (B)

.update_loop:
    # Load current src and dst from stack for plane-pointer setup
    movq    40(%rsp), %rax       # src
    movq    48(%rsp), %rcx       # dst

    # Compute loop limits (constant for the whole update)
    leaq    -16(%r12,%r12,8), %r9   # scalar_end_offset = (n-2)*8
    leaq    -40(%r12,%r12,8), %rdi  # vector_end_offset = (n-5)*8

    # Initialize plane pointers for i=1
    movq    %rax, %r10
    addq    %r14, %r10
    movq    %r10, 0(%rsp)        # src_base_i
    movq    %rax, 8(%rsp)        # src_base_i_m1
    movq    %rax, %r10
    addq    %r14, %r10
    addq    %r14, %r10
    movq    %r10, 16(%rsp)       # src_base_i_p1
    movq    %rcx, %r10
    addq    %r14, %r10
    movq    %r10, 24(%rsp)       # dst_base_i

    # i-loop counter = n-2
    movq    %r12, %r10
    subq    $2, %r10
    movq    %r10, 32(%rsp)       # i_counter

.i_loop:
    # Load plane pointers
    movq    0(%rsp), %r10        # src_base_i
    movq    8(%rsp), %r11        # src_base_i_m1
    movq    16(%rsp), %r15       # src_base_i_p1
    movq    24(%rsp), %rax       # dst_base_i

    # Set up row pointers for j=1
    addq    %r13, %r10           # src_cur_row
    addq    %r13, %r11           # src_im1_row
    addq    %r13, %r15           # src_ip1_row
    addq    %r13, %rax           # dst_cur_row
    movq    %r10, %rcx
    subq    %r13, %rcx           # src_jm1_row
    movq    %r10, %rdx
    addq    %r13, %rdx           # src_jp1_row

    # j-loop counter = n-2
    movq    %r12, %r8
    subq    $2, %r8

.j_loop:
    # Choose vector or scalar k-loop
    cmpq    $6, %r12
    jl      .scalar_loop_start

    # Vectorized k-loop (4 doubles per iteration)
    movq    $8, %rsi             # k_offset = 8 (k=1)
.vector_k_loop:
    vmovupd (%r10,%rsi), %ymm0           # center
    vmovupd -8(%r10,%rsi), %ymm1         # k-1
    vmovupd 8(%r10,%rsi), %ymm2          # k+1
    vmovupd (%rcx,%rsi), %ymm3           # j-1
    vmovupd (%rdx,%rsi), %ymm4           # j+1
    vmovupd (%r11,%rsi), %ymm5           # i-1
    vmovupd (%r15,%rsi), %ymm6           # i+1

    vaddpd  %ymm2, %ymm1, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7          # ymm7 = sum of six neighbors

    vmulpd  %ymm9, %ymm0, %ymm10         # 0.25 * center
    vmulpd  %ymm8, %ymm7, %ymm7          # 0.125 * sum_neighbors
    vaddpd  %ymm7, %ymm10, %ymm10        # result

    vmovupd %ymm10, (%rax,%rsi)          # store to dst_cur_row

    addq    $32, %rsi                    # advance by 4 doubles (32 bytes)
    cmpq    %rdi, %rsi
    jle     .vector_k_loop
    jmp     .scalar_loop                 # rsi now holds first scalar offset

.scalar_loop_start:
    movq    $8, %rsi                     # k_offset = 8 (k=1)

.scalar_loop:
    cmpq    %r9, %rsi
    jg      .end_k_loop

    # Scalar loads
    vmovsd  (%r10,%rsi), %xmm0           # center
    vmovsd  -8(%r10,%rsi), %xmm1         # k-1
    vmovsd  8(%r10,%rsi), %xmm2          # k+1
    vmovsd  (%rcx,%rsi), %xmm3           # j-1
    vmovsd  (%rdx,%rsi), %xmm4           # j+1
    vmovsd  (%r11,%rsi), %xmm5           # i-1
    vmovsd  (%r15,%rsi), %xmm6           # i+1

    vaddsd  %xmm2, %xmm1, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7          # xmm7 = sum of six neighbors

    vmulsd  %xmm9, %xmm0, %xmm0          # 0.25 * center
    vmulsd  %xmm8, %xmm7, %xmm7          # 0.125 * sum_neighbors
    vaddsd  %xmm7, %xmm0, %xmm0          # result

    vmovsd  %xmm0, (%rax,%rsi)           # store

    addq    $8, %rsi
    jmp     .scalar_loop

.end_k_loop:
    # Advance row pointers for next j
    addq    %r13, %r10
    addq    %r13, %rcx
    addq    %r13, %rdx
    addq    %r13, %r11
    addq    %r13, %r15
    addq    %r13, %rax

    decq    %r8
    jnz     .j_loop

    # Advance plane pointers for next i
    addq    %r14, 0(%rsp)
    addq    %r14, 8(%rsp)
    addq    %r14, 16(%rsp)
    addq    %r14, 24(%rsp)

    # Decrement i-counter
    subq    $1, 32(%rsp)
    jnz     .i_loop

    # Swap src and dst in memory for next update
    movq    40(%rsp), %rax
    movq    48(%rsp), %rcx
    movq    %rcx, 40(%rsp)
    movq    %rax, 48(%rsp)

    decq    %rbx
    jnz     .update_loop

.done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size heat3d, .-heat3d

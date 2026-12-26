.section .rodata
.align 32
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # Allocate stack space for n_minus_2 (8 bytes) and i_stride_save (8 bytes)
    sub $16, %rsp

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    mov %rsi, %r14          # R14 = n
    mov %rdx, %r8           # R8 = global_src (A)
    mov %rcx, %r9           # R9 = global_dst (B)
    shl $1, %rdi            # RDI = 2 * tsteps (total sub-steps)

    # Compute strides
    mov %r14, %r13
    shl $3, %r13            # R13 = j_stride = n * 8
    mov %r14, %r12
    imul %r13, %r12         # R12 = i_stride = n * n * 8

    # Compute n_minus_2 = n - 2
    mov %r14, %rax
    sub $2, %rax
    mov %rax, (%rsp)        # save n_minus_2

    # Compute vc = (n-2) / 4 (number of vector iterations)
    mov %rax, %r15
    shr $2, %r15            # R15 = vc

    # Broadcast constants
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_0_25(%rip),  %ymm15

    # Main loop over sub-steps
.Lsub_step_loop:
    # i loop: 1 <= i <= n-2
    mov $1, %rbx            # i = 1
.Li_loop:
    # j loop: 1 <= j <= n-2
    mov $1, %rbp            # j = 1
.Lj_loop:
    # Compute src_base = global_src + i*i_stride + j*j_stride
    mov %rbx, %rax
    imul %r12, %rax         # i * i_stride
    mov %rbp, %rcx
    imul %r13, %rcx         # j * j_stride
    add %rcx, %rax
    add %r8, %rax           # RAX = src_base

    # Compute dst_base = global_dst + i*i_stride + j*j_stride
    mov %rbx, %rcx
    imul %r12, %rcx
    mov %rbp, %rdx
    imul %r13, %rdx
    add %rdx, %rcx
    add %r9, %rcx           # RCX = dst_base

    # Neighbor plane base pointers (relative to src_base)
    lea (%rax, %r12), %rdx  # RDX = ip1_base (i+1)
    mov %rax, %rsi
    sub %r12, %rsi          # RSI = im1_base (i-1)
    lea (%rax, %r13), %rdi  # RDI = jp1_base (j+1)

    # Save i_stride (R12) to stack, compute jm1_base in R12
    mov %r12, 8(%rsp)       # save i_stride
    mov %rax, %r12
    sub %r13, %r12          # R12 = jm1_base (j-1)

    # Vectorized k loop (step 4)
    test %r15, %r15
    jz .Lscalar_k_loop      # skip if vc == 0

    mov %r15, %r10          # R10 = vc_counter
    mov $1, %r11            # R11 = k_index = 1
.Lvector_k_loop:
    # Load 4 doubles (32 bytes) for center and six neighbors
    vmovupd (%rax,%r11,8), %ymm0      # center
    vmovupd -8(%rax,%r11,8), %ymm1    # left (k-1)
    vmovupd 8(%rax,%r11,8), %ymm2     # right (k+1)
    vmovupd (%rdx,%r11,8), %ymm3      # ip1
    vmovupd (%rsi,%r11,8), %ymm4      # im1
    vmovupd (%rdi,%r11,8), %ymm5      # jp1
    vmovupd (%r12,%r11,8), %ymm6      # jm1

    # Compute: center*0.25 + 0.125*(left+right+ip1+im1+jp1+jm1)
    vmulpd %ymm15, %ymm0, %ymm0       # center * 0.25
    vaddpd %ymm2, %ymm1, %ymm1        # left + right
    vaddpd %ymm3, %ymm1, %ymm1        # + ip1
    vaddpd %ymm4, %ymm1, %ymm1        # + im1
    vaddpd %ymm5, %ymm1, %ymm1        # + jp1
    vaddpd %ymm6, %ymm1, %ymm1        # + jm1
    vmulpd %ymm14, %ymm1, %ymm1       # sum * 0.125
    vaddpd %ymm1, %ymm0, %ymm0        # result

    vmovupd %ymm0, (%rcx,%r11,8)      # store to dst

    add $4, %r11                      # k_index += 4
    dec %r10
    jnz .Lvector_k_loop

    # Scalar k loop for remainder (k from current R11 to n-2)
.Lscalar_k_loop:
    mov (%rsp), %r10                  # load n_minus_2
    cmp %r11, %r10
    jl .Lend_k_loop                   # if k_index > n-2, skip

.Lscalar_loop:
    vmovsd (%rax,%r11,8), %xmm0
    vmovsd -8(%rax,%r11,8), %xmm1
    vmovsd 8(%rax,%r11,8), %xmm2
    vmovsd (%rdx,%r11,8), %xmm3
    vmovsd (%rsi,%r11,8), %xmm4
    vmovsd (%rdi,%r11,8), %xmm5
    vmovsd (%r12,%r11,8), %xmm6

    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx,%r11,8)

    inc %r11
    cmp %r11, %r10
    jge .Lscalar_loop

.Lend_k_loop:
    # Restore i_stride for next j iteration
    mov 8(%rsp), %r12

    # Next j
    inc %rbp
    mov (%rsp), %rax                  # n_minus_2
    cmp %rbp, %rax
    jge .Lj_loop

    # Next i
    inc %rbx
    cmp %rbx, %rax
    jge .Li_loop

    # Swap global_src and global_dst for next sub-step
    mov %r8, %rax
    mov %r9, %r8
    mov %rax, %r9

    dec %rdi
    jnz .Lsub_step_loop

# Restore stack and registers
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d

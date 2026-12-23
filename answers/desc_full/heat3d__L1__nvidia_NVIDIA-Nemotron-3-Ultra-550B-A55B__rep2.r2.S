.section .rodata
.align 32
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers: RBX, RBP, R12-R15
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    mov %rsi, %r14          # R14 = n (constant)
    mov %rdx, %r8           # R8 = src array base (A)
    mov %rcx, %r9           # R9 = dst array base (B)
    shl $1, %rdi            # RDI = 2 * tsteps (total sub-steps)

    # Compute j_stride = n * 8
    mov %r14, %r12
    shl $3, %r12            # R12 = j_stride

    # Compute vector loop count vc = (n-2) / 4
    mov %r14, %r11
    sub $2, %r11
    shr $2, %r11            # R11 = vc (constant)

    # Broadcast constants to YMM registers
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_0_25(%rip),  %ymm15

    # Main loop over sub-steps (2 * tsteps)
.Lsub_step_loop:
    # i loop: 1 <= i <= n-2
    mov $1, %rbx            # RBX = i
.Li_loop:
    # j loop: 1 <= j <= n-2
    mov $1, %rbp            # RBP = j
.Lj_loop:
    # Compute i_stride = n * j_stride = n * n * 8
    mov %r14, %r10
    imul %r12, %r10         # R10 = i_stride

    # src_base = src + i*i_stride + j*j_stride
    mov %rbx, %rax
    imul %r10, %rax         # i * i_stride
    mov %rbp, %rcx
    imul %r12, %rcx         # j * j_stride
    add %rcx, %rax
    add %r8, %rax           # RAX = src_base

    # dst_base = dst + i*i_stride + j*j_stride
    mov %rbx, %rdx
    imul %r10, %rdx
    mov %rbp, %rcx
    imul %r12, %rcx
    add %rcx, %rdx
    add %r9, %rdx           # RDX = dst_base

    # Neighbor plane base pointers
    lea (%rax, %r10), %r13  # R13 = ip1_base (i+1)
    mov %rax, %r15
    sub %r10, %r15          # R15 = im1_base (i-1)
    lea (%rax, %r12), %rcx  # RCX = jp1_base (j+1)
    mov %rax, %r10
    sub %r12, %r10          # R10 = jm1_base (j-1)

    # Vectorized k loop (step 4)
    test %r11, %r11
    jz .Lscalar_k_loop      # skip if vc == 0

    # Save i (RBX) because we need RBX as vector loop counter
    push %rbx
    mov %r11, %rbx          # RBX = vc
    mov $1, %rsi            # RSI = k = 1
.Lvector_k_loop:
    # Load 4 doubles (32 bytes) for center and six neighbors using scaled indexing
    vmovupd (%rax,%rsi,8), %ymm0      # center
    vmovupd -8(%rax,%rsi,8), %ymm1    # left (k-1)
    vmovupd 8(%rax,%rsi,8), %ymm2     # right (k+1)
    vmovupd (%r15,%rsi,8), %ymm3      # im1
    vmovupd (%r13,%rsi,8), %ymm4      # ip1
    vmovupd (%r10,%rsi,8), %ymm5      # jm1
    vmovupd (%rcx,%rsi,8), %ymm6      # jp1

    # Compute: center*0.25 + 0.125*(left+right+im1+ip1+jm1+jp1)
    vmulpd %ymm15, %ymm0, %ymm0       # center * 0.25
    vaddpd %ymm2, %ymm1, %ymm1        # left + right
    vaddpd %ymm3, %ymm1, %ymm1        # + im1
    vaddpd %ymm4, %ymm1, %ymm1        # + ip1
    vaddpd %ymm5, %ymm1, %ymm1        # + jm1
    vaddpd %ymm6, %ymm1, %ymm1        # + jp1
    vmulpd %ymm14, %ymm1, %ymm1       # sum * 0.125
    vaddpd %ymm1, %ymm0, %ymm0        # result

    vmovupd %ymm0, (%rdx,%rsi,8)      # store to dst

    add $4, %rsi                      # k += 4
    dec %rbx
    jnz .Lvector_k_loop

    pop %rbx                          # restore i

# Scalar k loop for remainder (k from current RSI to n-2)
.Lscalar_k_loop:
    mov %r14, %r8
    sub $2, %r8                       # R8 = n-2 (temporary)
    cmp %rsi, %r8
    jl .Lend_k_loop

.Lscalar_loop:
    vmovsd (%rax,%rsi,8), %xmm0
    vmovsd -8(%rax,%rsi,8), %xmm1
    vmovsd 8(%rax,%rsi,8), %xmm2
    vmovsd (%r15,%rsi,8), %xmm3
    vmovsd (%r13,%rsi,8), %xmm4
    vmovsd (%r10,%rsi,8), %xmm5
    vmovsd (%rcx,%rsi,8), %xmm6

    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rdx,%rsi,8)

    inc %rsi
    cmp %rsi, %r8
    jle .Lscalar_loop

.Lend_k_loop:
    # Next j
    inc %rbp
    cmp %rbp, %r14
    jl .Lj_loop             # j < n

    # Next i
    inc %rbx
    cmp %rbx, %r14
    jl .Li_loop             # i < n

    # Swap src and dst for next sub-step
    mov %r8, %rax
    mov %r9, %r8
    mov %rax, %r9

    dec %rdi
    jnz .Lsub_step_loop

# Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d

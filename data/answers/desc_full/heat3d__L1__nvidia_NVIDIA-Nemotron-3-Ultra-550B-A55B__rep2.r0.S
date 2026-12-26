.section .rodata
.align 8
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

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rsi, %r14          # r14 = n
    mov %rdx, %r8           # r8 = src = A
    mov %rcx, %r9           # r9 = dst = B

    # Compute n*n
    mov %r14, %r15
    imul %r14, %r15         # r15 = n*n

    # Broadcast constants 0.125 and 0.25 to YMM registers
    vmovq c_0_125(%rip), %xmm14
    vpbroadcastsd %xmm14, %ymm14
    vmovq c_0_25(%rip), %xmm15
    vpbroadcastsd %xmm15, %ymm15

    # Each time step consists of two sub-steps, so total iterations = 2*tsteps
    add %rdi, %rdi          # rdi = 2 * tsteps
    jz .Ldone               # unlikely, but handle zero

.Ltime_loop:
    # --- Stencil computation: dst = f(src) ---
    # i loop (1 <= i <= n-2)
    mov $1, %rbx            # i = 1
.Li_loop:
    # j loop (1 <= j <= n-2)
    mov $1, %rbp            # j = 1
.Lj_loop:
    # Recompute n*n (r15 may have been used as loop counter)
    mov %r14, %r15
    imul %r14, %r15         # r15 = n*n

    # Compute strides in bytes
    mov %r15, %r10
    shl $3, %r10            # r10 = i_stride = n*n*8
    mov %r14, %r11
    shl $3, %r11            # r11 = j_stride = n*8

    # Compute base pointers for current (i,j)
    mov %rbx, %rax
    imul %r10, %rax         # i * i_stride
    mov %rbp, %rcx
    imul %r11, %rcx         # j * j_stride
    add %rcx, %rax
    add %r8, %rax           # rax = src_base

    mov %rbx, %rdx
    imul %r10, %rdx
    mov %rbp, %rcx
    imul %r11, %rcx
    add %rcx, %rdx
    add %r9, %rdx           # rdx = dst_base

    # Compute plane base pointers (overwrite strides)
    lea (%rax,%r10), %r12   # r12 = ip1_base
    mov %r10, %r15          # save i_stride
    mov %rax, %r10
    sub %r15, %r10          # r10 = im1_base

    lea (%rax,%r11), %r13   # r13 = jp1_base
    mov %r11, %r15          # save j_stride
    mov %rax, %r11
    sub %r15, %r11          # r11 = jm1_base

    # Determine vector loop count
    mov %r14, %r15
    sub $5, %r15            # n-5
    cmp $1, %r15
    jl .Lscalar_k_loop      # if n-5 < 1, skip vector loop

    mov %r14, %r15
    sub $6, %r15            # n-6
    shr $2, %r15            # (n-6)/4
    inc %r15                # vector_loop_count

    # Vectorized k loop (step 4)
    mov $1, %rsi            # k = 1
.Lvector_k_loop:
    mov %rsi, %rcx
    shl $3, %rcx            # k*8

    vmovupd (%rax,%rcx), %ymm0          # center
    vmovupd -8(%rax,%rcx), %ymm1        # left (k-1)
    vmovupd 8(%rax,%rcx), %ymm2         # right (k+1)
    vmovupd (%r10,%rcx), %ymm3          # im1
    vmovupd (%r12,%rcx), %ymm4          # ip1
    vmovupd (%r11,%rcx), %ymm5          # jm1
    vmovupd (%r13,%rcx), %ymm6          # jp1

    vmulpd %ymm15, %ymm0, %ymm0         # center * 0.25
    vaddpd %ymm2, %ymm1, %ymm1          # left + right
    vaddpd %ymm3, %ymm1, %ymm1          # + im1
    vaddpd %ymm4, %ymm1, %ymm1          # + ip1
    vaddpd %ymm5, %ymm1, %ymm1          # + jm1
    vaddpd %ymm6, %ymm1, %ymm1          # + jp1
    vmulpd %ymm14, %ymm1, %ymm1         # sum * 0.125
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx,%rcx)          # store to dst

    add $4, %rsi
    dec %r15
    jnz .Lvector_k_loop

.Lscalar_k_loop:
    # Scalar k loop for remainder
    mov %r14, %rcx
    sub $2, %rcx            # rcx = n-2
    cmp %rsi, %rcx
    jl .Lend_k_loop         # if k > n-2, skip

.Lscalar_loop:
    mov %rsi, %r15
    shl $3, %r15            # k*8

    vmovsd (%rax,%r15), %xmm0
    vmovsd -8(%rax,%r15), %xmm1
    vmovsd 8(%rax,%r15), %xmm2
    vmovsd (%r10,%r15), %xmm3
    vmovsd (%r12,%r15), %xmm4
    vmovsd (%r11,%r15), %xmm5
    vmovsd (%r13,%r15), %xmm6

    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rdx,%r15)

    inc %rsi
    cmp %rsi, %rcx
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
    jnz .Ltime_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d

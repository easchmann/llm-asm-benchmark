.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Allocate stack space for locals (6 slots * 8 = 48 bytes, keeps stack 16-byte aligned)
    subq $48, %rsp

    # Load constants into YMM8 and YMM9 (broadcast to all lanes)
    vbroadcastsd const_0_125(%rip), %ymm8
    vbroadcastsd const_0_25(%rip), %ymm9

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq %rsi, %rbx            # n
    movq %rdx, %r8             # src_base = A
    movq %rcx, %r9             # dst_base = B

    # Compute n_sq = n * n
    movq %rbx, %rax
    imulq %rbx, %rax
    movq %rax, %rbp            # n_sq

    # Compute strides in bytes
    leaq (,%rbx,8), %r13       # stride_j = n * 8
    leaq (,%rbp,8), %r14       # stride_i = n_sq * 8

    # Compute vec_count = (n-2)/4, rem_count = (n-2)%4
    movq %rbx, %rax
    subq $2, %rax              # n-2
    movq $4, %rcx
    xorq %rdx, %rdx
    divq %rcx                  # RAX = vec_count, RDX = rem_count
    movq %rax, %r15            # vec_count
    # rem_count not kept in register; computed when needed

    # Compute i_stride_total = (n-2) * stride_i
    movq %rax, %rcx            # vec_count
    shlq $2, %rcx              # vec_count * 4
    addq %rdx, %rcx            # n-2
    movq %rcx, %rax
    imulq %r14, %rax           # (n-2) * stride_i
    movq %rax, 0(%rsp)         # i_stride_total

    # Compute j_stride_total = (n-2) * stride_j
    movq %rcx, %rax            # n-2
    imulq %r13, %rax           # (n-2) * stride_j
    movq %rax, 8(%rsp)         # j_stride_total

    # Total steps = 2 * tsteps
    movq %rdi, %r12
    shlq $1, %r12              # total_steps

.step_loop:
    testq %r12, %r12
    jz .end_step_loop

    # Save total_steps to stack slot 32(%rsp)
    movq %r12, 32(%rsp)

    # Use R12 for i_base
    movq %r8, %r12             # src_base
    addq %r14, %r12            # i_base = src_base + stride_i (i=1)

    # Compute i_max = src_base + i_stride_total
    movq %r8, %rax
    addq 0(%rsp), %rax
    movq %rax, 16(%rsp)        # i_max

.i_loop:
    # Check if i_base > i_max
    movq 16(%rsp), %rax
    cmpq %rax, %r12
    jg .i_loop_done

    # Set up j_base = i_base + stride_j (j=1)
    movq %r12, %rdx
    addq %r13, %rdx            # j_base

    # Compute j_max = i_base + j_stride_total
    movq %r12, %rax
    addq 8(%rsp), %rax
    movq %rax, 24(%rsp)        # j_max

.j_loop:
    # Check if j_base > j_max
    movq 24(%rsp), %rax
    cmpq %rax, %rdx
    jg .j_loop_done

    # Set up pointers for k loop
    # center_ptr = j_base + 8 -> RAX
    leaq 8(%rdx), %rax
    # dst_ptr = dst_base + (j_base - src_base) + 8 -> RCX
    leaq (%r9,%rdx), %rcx
    subq %r8, %rcx
    addq $8, %rcx
    # jm1_ptr = center_ptr - stride_j -> RSI
    leaq 8(%rdx), %rsi
    subq %r13, %rsi
    # im1_ptr = center_ptr - stride_i -> RDI
    leaq 8(%rdx), %rdi
    subq %r14, %rdi

    # Vector loop counter
    movq %r15, %r10
    testq %r10, %r10
    jz .scalar_prep

.vector_loop:
    vmovupd (%rax), %ymm0           # center
    vmovupd -8(%rax), %ymm1         # km1
    vmovupd 8(%rax), %ymm2          # kp1
    vmovupd (%rsi), %ymm3           # jm1
    vmovupd (%rax,%r13), %ymm4      # jp1 = center_ptr + stride_j
    vmovupd (%rdi), %ymm5           # im1
    vmovupd (%rax,%r14), %ymm6      # ip1 = center_ptr + stride_i

    # sum6 = km1 + kp1 + jm1 + jp1 + im1 + ip1
    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    vmulpd %ymm8, %ymm7, %ymm7      # *0.125
    vmulpd %ymm9, %ymm0, %ymm0      # *0.25
    vaddpd %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx)           # store result

    addq $32, %rax
    addq $32, %rcx
    addq $32, %rsi
    addq $32, %rdi
    decq %r10
    jnz .vector_loop

.scalar_prep:
    # Compute rem_count = (n-2) - vec_count*4
    movq %rbx, %r11
    subq $2, %r11
    movq %r15, %rax
    shlq $2, %rax
    subq %rax, %r11
    testq %r11, %r11
    jz .j_advance

.scalar_loop:
    movsd (%rax), %xmm0
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2
    movsd (%rsi), %xmm3
    movsd (%rax,%r13), %xmm4
    movsd (%rdi), %xmm5
    movsd (%rax,%r14), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)

    addq $8, %rax
    addq $8, %rcx
    addq $8, %rsi
    addq $8, %rdi
    decq %r11
    jnz .scalar_loop

.j_advance:
    addq %r13, %rdx            # j_base += stride_j
    jmp .j_loop

.j_loop_done:
    addq %r14, %r12            # i_base += stride_i
    jmp .i_loop

.i_loop_done:
    # Restore total_steps, decrement, and loop
    movq 32(%rsp), %r12
    decq %r12
    jmp .step_loop

.end_step_loop:
    # Epilogue
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d

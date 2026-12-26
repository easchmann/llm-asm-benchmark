.section .rodata
.align 8
two: .quad 0x4000000000000000          # 2.0
one_eighth: .quad 0x3FC0000000000000   # 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                   # space for vec_iters, scalar_count, n_minus_2, padding

    # Arguments: RDI=tsteps, RSI=n, RDX=A, RCX=B
    mov rbx, rdi                  # tsteps
    shl rbx, 1                    # 2*tsteps
    mov r12, rsi                  # n
    mov r13, rdx                  # A base (will become current src)
    mov r14, rcx                  # B base (will become current dst)

    # Compute strides in bytes
    mov rax, r12
    imul rax, r12                 # n*n
    shl rax, 3                    # *8
    mov r15, rax                  # stride_i = n*n*8

    mov rax, r12
    shl rax, 3                    # *8
    mov rbp, rax                  # stride_j = n*8

    # Compute n_minus_2, vec_iters, scalar_count
    mov rax, r12
    sub rax, 2                    # n-2
    mov [rsp+16], rax             # store n_minus_2

    xor rdx, rdx
    mov rcx, 4
    div rcx                       # RAX = vec_iters, RDX = scalar_count
    mov [rsp], rax                # vec_iters
    mov [rsp+8], rdx              # scalar_count

    # Broadcast constants to YMM registers
    vbroadcastsd ymm8, [rel two]          # ymm8 = 2.0
    vbroadcastsd ymm9, [rel one_eighth]   # ymm9 = 0.125

    # Main timestep loop (2*tsteps iterations)
.timestep_loop:
    # Kernel with src=r13, dst=r14
    mov r8, [rsp+16]              # n_minus_2

    # i-loop (1 <= i <= n-2)
    mov r10, 1                    # i = 1
    # base_offset for i=1, j=1, k=1: stride_i + stride_j + 8
    mov rdi, r15
    add rdi, rbp
    add rdi, 8

.i_loop:
    mov rsi, rdi                  # base_offset_j
    mov r11, 1                    # j = 1

.j_loop:
    # Initialize pointers for k=1
    # p_center = src + base_offset
    mov rax, r13
    add rax, rsi
    # p_im1 = p_center - stride_i
    mov rcx, rax
    sub rcx, r15
    # p_jm1 = p_center - stride_j
    mov rdx, rax
    sub rdx, rbp
    # p_dst = dst + base_offset
    mov r9, r14
    add r9, rsi

    # Vectorized loop (4 doubles per iteration)
    mov r12, [rsp]                # vec_iters
    test r12, r12
    jz .scalar_loop

.vec_loop:
    vmovupd ymm0, [rax]               # center
    vmovupd ymm1, [rax + r15]         # i+1
    vmovupd ymm2, [rcx]               # i-1
    vmovupd ymm3, [rax + rbp]         # j+1
    vmovupd ymm4, [rdx]               # j-1
    vmovupd ymm5, [rax + 8]           # k+1
    vmovupd ymm6, [rax - 8]           # k-1

    vaddpd ymm7, ymm1, ymm2
    vaddpd ymm7, ymm7, ymm3
    vaddpd ymm7, ymm7, ymm4
    vaddpd ymm7, ymm7, ymm5
    vaddpd ymm7, ymm7, ymm6

    vmulpd ymm0, ymm0, ymm8           # 2*center
    vaddpd ymm7, ymm7, ymm0

    vmulpd ymm7, ymm7, ymm9           # *0.125

    vmovupd [r9], ymm7                # store to dst

    add rax, 32
    add rcx, 32
    add rdx, 32
    add r9, 32
    dec r12
    jnz .vec_loop

    # Scalar cleanup loop
.scalar_loop:
    mov r12, [rsp+8]                # scalar_count
    test r12, r12
    jz .j_loop_next

.scalar_loop_body:
    vmovsd xmm0, [rax]
    vmovsd xmm1, [rax + r15]
    vmovsd xmm2, [rcx]
    vmovsd xmm3, [rax + rbp]
    vmovsd xmm4, [rdx]
    vmovsd xmm5, [rax + 8]
    vmovsd xmm6, [rax - 8]

    vaddsd xmm7, xmm1, xmm2
    vaddsd xmm7, xmm7, xmm3
    vaddsd xmm7, xmm7, xmm4
    vaddsd xmm7, xmm7, xmm5
    vaddsd xmm7, xmm7, xmm6

    vmulsd xmm0, xmm0, [rel two]
    vaddsd xmm7, xmm7, xmm0

    vmulsd xmm7, xmm7, [rel one_eighth]

    vmovsd [r9], xmm7

    add rax, 8
    add rcx, 8
    add rdx, 8
    add r9, 8
    dec r12
    jnz .scalar_loop_body

.j_loop_next:
    add rsi, rbp                    # next j
    inc r11
    cmp r11, r8
    jle .j_loop

    add rdi, r15                    # next i
    inc r10
    cmp r10, r8
    jle .i_loop

    # Swap src and dst for next half-step
    xchg r13, r14
    dec rbx
    jnz .timestep_loop

    # Epilogue
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size heat3d, .-heat3d

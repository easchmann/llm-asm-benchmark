.section .text
.code64
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14

    # r12 = n_vec = n & -4 (number of columns processed in vector chunks)
    mov r12, rsi
    and r12, -4

    # r13 = stride_B = 8 * n (row stride of B in bytes)
    mov r13, rsi
    shl r13, 3

    # r14 = stride_A = 8 * m (row stride of A in bytes)
    mov r14, rdi
    shl r14, 3

    # Broadcast alpha to all lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Initialize row index i = 0, pointer to row i of B
    xor r9, r9
    mov r8, rcx

.Louter:
    cmp r9, rdi          # if i >= m, exit outer loop
    jge .Lend_outer

    # Initialize k = i + 1
    lea r11, [r9 + 1]

    # Initialize pointer to row k of B: B_k = B_i + stride_B
    lea r10, [r8 + r13]

    # Compute initial pointer to A[k][i] for k = i+1:
    # A_ki = A + 8*((i+1)*m + i) = A + stride_A + i*stride_A + 8*i
    mov rax, r9
    imul rax, r14        # rax = i * 8*m
    add rax, r14         # + 8*m
    lea rax, [rax + r9*8] # + 8*i
    add rax, rdx         # + A

.Linner:
    cmp r11, rdi         # if k >= m, exit inner loop
    jge .Lend_inner

    # Load A[k][i] into xmm1 and broadcast to ymm2
    vmovsd xmm1, [rax]
    vbroadcastsd ymm2, xmm1

    # Vector loop over columns (4 doubles per iteration)
    xor rbx, rbx
    cmp r12, 0
    jle .Lscalar_start   # skip vector loop if n_vec == 0

.Lvec_loop:
    vmovupd ymm3, [r10 + rbx*8]   # load B[k][j..j+3]
    vmulpd ymm3, ymm3, ymm2       # multiply by A[k][i]
    vaddpd ymm3, ymm3, [r8 + rbx*8] # add B[i][j..j+3]
    vmovupd [r8 + rbx*8], ymm3    # store back to B[i][j..j+3]
    add rbx, 4
    cmp rbx, r12
    jl .Lvec_loop

.Lscalar_start:
    # Scalar loop for remaining columns
    mov rbx, r12
.Lscalar_loop:
    cmp rbx, rsi
    jge .Lend_scalar
    vmovsd xmm3, [r10 + rbx*8]   # load B[k][j]
    vmulsd xmm3, xmm3, xmm1      # multiply by A[k][i]
    vaddsd xmm3, xmm3, [r8 + rbx*8] # add B[i][j]
    vmovsd [r8 + rbx*8], xmm3    # store back to B[i][j]
    inc rbx
    jmp .Lscalar_loop

.Lend_scalar:
    # Advance to next k
    inc r11
    add r10, r13        # B_k += stride_B
    add rax, r14        # A_ki += stride_A
    jmp .Linner

.Lend_inner:
    # Scale row i by alpha
    # Vector scale
    xor rbx, rbx
    cmp r12, 0
    jle .Lscale_scalar_start
.Lscale_vec:
    vmovupd ymm3, [r8 + rbx*8]
    vmulpd ymm3, ymm3, ymm0
    vmovupd [r8 + rbx*8], ymm3
    add rbx, 4
    cmp rbx, r12
    jl .Lscale_vec

.Lscale_scalar_start:
    # Scalar scale
    mov rbx, r12
.Lscale_scalar:
    cmp rbx, rsi
    jge .Lend_scale_scalar
    vmovsd xmm3, [r8 + rbx*8]
    vmulsd xmm3, xmm3, xmm0
    vmovsd [r8 + rbx*8], xmm3
    inc rbx
    jmp .Lscale_scalar

.Lend_scale_scalar:
    # Advance to next row i
    inc r9
    add r8, r13         # B_i += stride_B
    jmp .Louter

.Lend_outer:
    vzeroupper
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.size trmm, .-trmm

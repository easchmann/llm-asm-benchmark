    .section .note.GNU-stack,"",@progbits
    .globl bicg
    .type bicg, @function

bicg:
    push rbp
    mov rbp, rsp
    sub rsp, 80

    # Save arguments to callee-saved registers
    mov r10, r9           # r10 = p
    mov r9, [rbp+16]      # r9  = r (7th arg, on stack)
    mov r12, rdi          # r12 = m
    mov r13, rsi          # r13 = n
    mov r14, rdx          # r14 = A
    mov r15, rcx          # r15 = s
    mov r11, r8           # r11 = q

    xor rax, rax          # i = 0
.row_loop:
    cmp rax, r13
    jge .done_rows

    # Load r[i] and broadcast to all 8 lanes
    vmovsd xmm5, [r9 + rax*8]
    vmovddup ymm0, xmm5   # ymm0 = r[i] broadcast

    # Initialize accumulators
    vpxor ymm1, ymm1, ymm1   # vector accumulator for q[i]
    vpxor xmm6, xmm6, xmm6   # scalar accumulator for tail

    # Compute row start pointer: &A[i*m]
    imul rcx, rax, r12
    lea rcx, [r14 + rcx*8]

    # Split m into full 8-element chunks and tail
    mov rsi, r12
    shr rsi, 3              # rsi = m / 8
    mov rdi, r12
    and rdi, 7              # rdi = m % 8
    xor rdx, rdx            # rdx = byte offset within row

.inner_loop:
    jz .tail
    dec rsi

    # Load 8 elements of A row i
    vmovupd ymm2, [rcx + rdx]
    # Load 8 elements of p
    vmovupd ymm3, [r10 + rdx]

    # s[j..j+7] += A_chunk * r[i]
    vmulpd ymm4, ymm2, ymm0
    vaddpd ymm4, ymm4, [r15 + rdx]
    vmovupd [r15 + rdx], ymm4

    # q_acc += A_chunk * p_chunk
    vmulpd ymm3, ymm2, ymm3
    vaddpd ymm1, ymm1, ymm3

    add rdx, 64
    jmp .inner_loop

.tail:
    test rdi, rdi
    jz .reduce_q

    xor rsi, rsi
.tail_loop:
    cmp rsi, rdi
    jge .reduce_q
    vmovsd xmm2, [rcx + rdx]       # a = A[i*m + j]
    vmulsd xmm4, xmm2, xmm5        # a * r[i]
    vaddsd [r15 + rdx], xmm4      # s[j] += a * r[i]
    vmovsd xmm3, [r10 + rdx]      # p[j]
    vmulsd xmm2, xmm2, xmm3       # a * p[j]
    vaddsd xmm6, xmm6, xmm2       # q_scalar_acc += a * p[j]
    add rdx, 8
    inc rsi
    jmp .tail_loop

.reduce_q:
    # Horizontally reduce ymm1 (8 doubles) to a scalar
    movapd [rsp], ymm1
    vmovsd xmm2, [rsp]
    vaddsd xmm2, xmm2, [rsp+8]
    vaddsd xmm2, xmm2, [rsp+16]
    vaddsd xmm2, xmm2, [rsp+24]
    vaddsd xmm2, xmm2, [rsp+32]
    vaddsd xmm2, xmm2, [rsp+40]
    vaddsd xmm2, xmm2, [rsp+48]
    vaddsd xmm2, xmm2, [rsp+56]
    # Add tail contribution
    vaddsd xmm2, xmm2, xmm6

    # Store q[i]
    vmovsd [r11 + rax*8], xmm2

    inc rax
    jmp .row_loop

.done_rows:
    vzeroupper
    leave
    ret

.size bicg, .-bicg

.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved integer registers (6 registers = 48 bytes)
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load stack parameters x and y (now at 56(%rsp) and 64(%rsp) after 6 pushes)
    mov     56(%rsp), %rbx        # x
    mov     64(%rsp), %rbp        # y

    # Allocate stack space for saving callee-saved XMM registers (xmm6, xmm7)
    sub     $32, %rsp
    vmovapd %xmm6, (%rsp)
    vmovapd %xmm7, 16(%rsp)

    # Save parameters to callee-saved registers
    mov     %rdi, %r12            # n
    mov     %rcx, %r13            # A
    mov     %r8,  %r14            # B
    mov     %r9,  %r15            # tmp
    # x in %rbx, y in %rbp (already loaded)
    vmovapd %xmm0, %xmm6          # alpha
    vmovapd %xmm1, %xmm7          # beta

    # Compute n8 = n * 8 (size of one row in bytes)
    mov     %r12, %rax
    shl     $3, %rax
    mov     %rax, %rdi            # rdi = n8 (caller-saved, ok to use)

    # -----------------------------------------------------------------
    # First pass: tmp = alpha * A * x
    # -----------------------------------------------------------------
    xor     %r10, %r10            # i = 0
    mov     %r13, %rsi            # row_ptr = A

.loop_A:
    cmp     %r10, %r12
    jge     .done_A

    # Dot product of row rsi and vector x (rbx), length r12
    vxorpd  %ymm3, %ymm3, %ymm3   # clear accumulator
    xor     %r11, %r11            # j = 0
    mov     %r12, %rax
    and     $-4, %rax             # rax = n & ~3
    test    %rax, %rax
    jz      .scalar_loop_A

.vector_loop_A:
    vmovupd (%rsi,%r11,8), %ymm4
    vmovupd (%rbx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $4, %r11
    cmp     %r11, %rax
    jg      .vector_loop_A

.scalar_loop_A:
    # Horizontal reduction of ymm3 (4 elements -> 1)
    vextractf128 $1, %ymm3, %xmm4     # upper 2 elements
    vaddpd  %xmm4, %xmm3, %xmm3       # add upper to lower -> [sum0+sum2, sum1+sum3]
    vhaddpd %xmm3, %xmm3, %xmm3       # horizontal add -> [sum0+sum1+sum2+sum3, ...]

    cmp     %r11, %r12
    jle     .dot_done_A

.scalar_iter_A:
    vmovsd  (%rsi,%r11,8), %xmm4
    vmovsd  (%rbx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %r11
    cmp     %r11, %r12
    jg      .scalar_iter_A

.dot_done_A:
    # Scale by alpha and store to tmp[i]
    vmulsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r10,8)

    # Advance to next row
    add     %rdi, %rsi            # row_ptr += n8
    inc     %r10
    jmp     .loop_A

.done_A:
    # -----------------------------------------------------------------
    # Second pass: y = beta * B * x
    # -----------------------------------------------------------------
    xor     %r10, %r10            # i = 0
    mov     %r14, %rsi            # row_ptr = B

.loop_B:
    cmp     %r10, %r12
    jge     .done_B

    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %r11, %r11
    mov     %r12, %rax
    and     $-4, %rax
    test    %rax, %rax
    jz      .scalar_loop_B

.vector_loop_B:
    vmovupd (%rsi,%r11,8), %ymm4
    vmovupd (%rbx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $4, %r11
    cmp     %r11, %rax
    jg      .vector_loop_B

.scalar_loop_B:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    cmp     %r11, %r12
    jle     .dot_done_B

.scalar_iter_B:
    vmovsd  (%rsi,%r11,8), %xmm4
    vmovsd  (%rbx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %r11
    cmp     %r11, %r12
    jg      .scalar_iter_B

.dot_done_B:
    vmulsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp,%r10,8)

    add     %rdi, %rsi
    inc     %r10
    jmp     .loop_B

.done_B:
    # -----------------------------------------------------------------
    # Final pass: y += tmp
    # -----------------------------------------------------------------
    xor     %r10, %r10
    mov     %r12, %rax
    and     $-4, %rax
    test    %rax, %rax
    jz      .scalar_add_loop

.vector_add_loop:
    vmovupd (%rbp,%r10,8), %ymm0
    vmovupd (%r15,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r10,8)
    add     $4, %r10
    cmp     %r10, %rax
    jg      .vector_add_loop

.scalar_add_loop:
    cmp     %r10, %r12
    jge     .done_add
.scalar_add_iter:
    vmovsd  (%rbp,%r10,8), %xmm0
    vmovsd  (%r15,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r10,8)
    inc     %r10
    cmp     %r10, %r12
    jl      .scalar_add_iter

.done_add:
    # Restore callee-saved XMM registers
    vmovapd (%rsp), %xmm6
    vmovapd 16(%rsp), %xmm7
    add     $32, %rsp

    # Restore callee-saved integer registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gesummv, .-gesummv

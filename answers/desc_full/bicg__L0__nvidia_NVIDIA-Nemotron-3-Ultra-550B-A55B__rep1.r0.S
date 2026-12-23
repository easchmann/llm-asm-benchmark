.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing registers
    mov r10, 8(%rsp)          # r10 = r

    # Save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Move arguments to callee-saved registers
    mov r12, rdi              # r12 = m
    mov r13, rsi              # r13 = n
    mov r14, rdx              # r14 = A
    mov r15, rcx              # r15 = s
    mov rbx, r8               # rbx = q
    mov rbp, r9               # rbp = p

    # Initialize s to zero (vectorized)
    vxorpd ymm0, ymm0, ymm0
    xor rax, rax
    mov rcx, r12
    shr rcx, 2                # rcx = m / 4
    test rcx, rcx
    jz 1f
    .Linit_vec:
        vmovupd [r15 + rax*8], ymm0
        add rax, 4
        dec rcx
        jnz .Linit_vec
    1:
    mov rcx, r12
    and rcx, 3                # rcx = m % 4
    test rcx, rcx
    jz .Linit_done
    .Linit_scalar:
        mov qword [r15 + rax*8], 0
        inc rax
        dec rcx
        jnz .Linit_scalar
    .Linit_done:

    # Outer loop over i (0 to n-1)
    xor r11, r11              # r11 = i
    .Louter_loop:
        cmp r11, r13
        jge .Louter_done

        # Broadcast r[i] to ymm0
        vmovsd xmm0, [r10 + r11*8]
        vbroadcastsd ymm0, xmm0

        # q_i scalar accumulator (xmm6)
        vxorpd xmm6, xmm6, xmm6

        # q_i vector accumulator (ymm1)
        vxorpd ymm1, ymm1, ymm1

        # Compute base address of A row i: A + i*m*8
        mov rdx, r11
        imul rdx, r12
        lea rdx, [r14 + rdx*8]    # rdx = &A[i*m]

        # Inner loop over j (0 to m-1)
        xor rax, rax
        .Linner_loop:
            cmp rax, r12
            jge .Linner_done

            # Check if at least 4 elements remain
            mov rcx, r12
            sub rcx, rax
            cmp rcx, 4
            jl .Linner_scalar

            # Vectorized body (4 doubles)
            vmovupd ymm2, [rdx + rax*8]      # load A[i*m + j .. j+3]
            vmovupd ymm3, [rbp + rax*8]      # load p[j .. j+3]

            # q_i += A * p
            vmulpd ymm4, ymm2, ymm3
            vaddpd ymm1, ymm1, ymm4

            # s += r[i] * A
            vmulpd ymm4, ymm2, ymm0
            vmovupd ymm5, [r15 + rax*8]      # load s[j .. j+3]
            vaddpd ymm5, ymm5, ymm4
            vmovupd [r15 + rax*8], ymm5      # store s[j .. j+3]

            add rax, 4
            jmp .Linner_loop

        .Linner_scalar:
            # Scalar remainder for one element
            movsd xmm2, [rdx + rax*8]        # A[i*m + j]
            mulsd xmm2, [rbp + rax*8]        # A * p
            addsd xmm6, xmm2                 # accumulate q_i scalar

            movsd xmm3, [rdx + rax*8]        # A[i*m + j]
            mulsd xmm3, xmm0                 # r[i] * A
            addsd xmm3, [r15 + rax*8]        # + s[j]
            movsd [r15 + rax*8], xmm3        # store s[j]

            inc rax
            jmp .Linner_loop

        .Linner_done:
            # Horizontal sum of ymm1 (4 doubles) and add to xmm6
            vextractf128 xmm7, ymm1, 1       # high 128 bits
            vaddpd xmm1, xmm1, xmm7          # xmm1 = low + high (2 doubles)
            vhaddpd xmm1, xmm1, xmm1         # xmm1[0] = sum of the two doubles
            addsd xmm6, xmm1                 # add to scalar accumulator

            # Store q[i]
            movsd [rbx + r11*8], xmm6

        inc r11
        jmp .Louter_loop

    .Louter_done:

    # Restore callee-saved registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size bicg, .-bicg

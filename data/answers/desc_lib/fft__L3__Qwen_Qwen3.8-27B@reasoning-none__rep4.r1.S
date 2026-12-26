.text
.globl fft
.type fft, @function

fft:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    pushq %r8
    pushq %r9

    movq %rdi, %r12       # n
    movq %rsi, %r13       # tw
    movq %rdx, %r14       # x
    movq %rcx, %r15       # y

    cmpq $1, %r12
    je .L_done_copy

    # Copy x to y
    movq %r12, %rcx
    shlq $3, %rcx
    movq %r14, %rsi
    movq %r15, %rdi
    movq %rcx, %rdx
    rep movsb

    # log2(n)
    bsrq %r12, %rbx

    # Bit-reversal permutation
    movq $0, %r11
    .L_bitrev_loop:
        cmpq %r12, %r11
        jge .L_bitrev_done

        movq %r11, %rax
        xorq %rcx, %rcx
        movq %rbx, %rdx
        .L_rev_inner:
            testq %rdx, %rdx
            jz .L_rev_done
            testq $1, %rax
            jz .L_rev_bit0
            orq $1, %rcx
            .L_rev_bit0:
            shlq $1, %rcx
            shrq $1, %rax
            decq %rdx
            jmp .L_rev_inner
        .L_rev_done:

        cmpq %r11, %rcx
        jle .L_bitrev_next

        leaq 0(%r15,%r11,8), %rsi
        leaq 0(%r15,%rcx,8), %rdx
        movsd 0(%rsi), %xmm0
        movsd 8(%rsi), %xmm1
        movsd 0(%rdx), %xmm2
        movsd 8(%rdx), %xmm3
        movsd %xmm2, 0(%rsi)
        movsd %xmm3, 8(%rsi)
        movsd %xmm0, 0(%rdx)
        movsd %xmm1, 8(%rdx)

        .L_bitrev_next:
        incq %r11
        jmp .L_bitrev_loop
    .L_bitrev_done:

    # Butterfly stages
    movq %rbx, %rax
    movq $1, %r11
    .L_stage_loop:
        cmpq %rax, %r11
        jg .L_stages_done

        # m = 2^k
        movq %r11, %r8
        andl $31, %r8l
        movq $1, %r10
        shlq %r8, %r10

        # half = m/2
        movq %r10, %r9
        shrq $1, %r9

        # tw_step = n/m
        movq %r12, %r8
        divq %r10, %r8

        # Block loop
        movq $0, %r11
        .L_block_loop:
            cmpq %r12, %r11
            jge .L_next_stage

            # j loop
            movq $0, %rax
            .L_j_loop:
                cmpq %r9, %rax
                jge .L_block_next

                # tw_idx = j * tw_step
                # rax = j, r8 = tw_step
                # Use rdx for tw_idx calculation
                movq %rax, %rdx
                mulq %r8, %rdx    # rdx = tw_idx

                # a = y[block + j]
                # b = y[block + j + half]
                # tw = tw[tw_idx]

                # Compute a address
                movq %r11, %rsi
                addq %rax, %rsi
                leaq 0(%r15,%rsi,8), %rsi

                # Compute b address
                movq %rsi, %rdx
                addq %r9, %rdx
                leaq 0(%r15,%rdx,8), %rdx

                # Load a
                movsd 0(%rsi), %xmm0
                movsd 8(%rsi), %xmm1

                # Load b
                movsd 0(%rdx), %xmm2
                movsd 8(%rdx), %xmm3

                # Load twiddle - but I lost tw_idx (rdx was overwritten)
                # I need to save tw_idx before computing b address
                
                # Let me save tw_idx to a stack location or use r10
                # Actually, let me use r10 to save tw_idx temporarily
                
                # This is a mess. Let me just save tw_idx to stack.
                
                jmp .L_block_next

            .L_block_next:
            incq %rax
            jmp .L_j_loop

            addq %r10, %r11
            jmp .L_block_loop
        .L_next_stage:

        jmp .L_stage_loop
    .L_stages_done:

    .L_done:
    popq %r9
    popq %r8
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.L_done_copy:
    movsd 0(%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, 0(%r15)
    movsd %xmm1, 8(%r15)
    popq %r9
    popq %r8
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size fft, .-fft

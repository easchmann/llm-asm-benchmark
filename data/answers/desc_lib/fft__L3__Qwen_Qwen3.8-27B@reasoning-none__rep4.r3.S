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
    je .L_done_n1

    # Copy x to y
    movq %r12, %rcx
    shlq $1, %rcx          # rcx = 2*n (number of doubles)
    movq %r14, %rsi
    movq %r15, %rdi
    movq %rcx, %rdx
    rep movsb

    # log2(n)
    bsrq %r12, %rbx        # rbx = log2(n) = L

    # Bit-reversal permutation
    # For i from 0 to n-1:
    #   rev = bit_reverse(i, L)
    #   if i < rev: swap y[i] and y[rev]
    movq $0, %r11
    .L_bitrev_loop:
        cmpq %r12, %r11
        jge .L_bitrev_done

        # Compute bit-reversal of r11 with L bits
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

        # Swap y[r11] and y[rcx]
        # Each complex number is 2 doubles = 16 bytes
        leaq 0(%r15,%r11,16), %rsi
        leaq 0(%r15,%rcx,16), %rdx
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
    # Stage k = 1, 2, ..., L (where L = log2(n))
    # For each stage:
    #   m = 2^k  (size of each sub-DFT)
    #   half = m/2
    #   tw_step = n / m  (index in tw for each butterfly)
    #   num_blocks = n / m
    #   For each block b:
    #     For j = 0 to half-1:
    #       base = b * m
    #       a = y[base + j]
    #       b_elem = y[base + j + half]
    #       w = tw[(j * tw_step) % (n/2)]
    #       t = w * b_elem
    #       y[base + j] = a + t
    #       y[base + j + half] = a - t

    # We'll iterate stages from k=1 to k=L
    movq $1, %r11          # r11 = current stage k
    .L_stage_loop:
        cmpq %rbx, %r11
        jg .L_stages_done

        # m = 2^k
        movq $1, %r8
        shlq %r11, %r8     # r8 = 2^k = m
        movq %r8, %r9
        shrq $1, %r9       # r9 = m/2 = half
        # tw_step = n / m
        movq %r12, %rax
        divq %r8            # rax = n / m = tw_step
        movq %rax, %r10     # r10 = tw_step
        # num_blocks = n / m = tw_step
        movq %r10, %r11_tmp  # we'll use a different approach

        # Iterate over blocks
        # For b = 0 to num_blocks - 1:
        movq $0, %rax       # rax = block index b
        movq %r10, %rcx     # rcx = num_blocks
        .L_block_loop:
            testq %rcx, %rcx
            jle .L_block_done

            # base = b * m
            # b is in rax, m is in r8
            # Compute base = b * m
            movq %rax, %r10
            imulq %r8, %r10  # r10 = b * m

            # For j = 0 to half-1:
            movq $0, %r11    # r11 = j
            movq %r9, %rdx   # rdx = half
            .L_j_loop:
                testq %rdx, %rdx
                jle .L_j_done

                # a_idx = base + j
                # b_idx = base + j + half
                # tw_idx = (j * tw_step) % (n/2)
                # But since j < half = m/2 and tw_step = n/m,
                # j * tw_step < (m/2) * (n/m) = n/2, so no modulo needed.
                movq %r11, %rax
                imulq %r10, %rax  # Wait, r10 was overwritten. Let me use different regs.

                # Let me restructure: use specific registers
                # r14 = x, r15 = y, r12 = n, r13 = tw
                # r8 = m, r9 = half, r10 = tw_step, rbx = L
                # For current block b (in %rbp?), j in %r11
                # Let me save b in rbp

                # Actually, let me redo this more carefully with proper register allocation

                # Let's use:
                # %rbp = b (block index)
                # %r11 = j
                # %r8 = m
                # %r9 = half
                # %r10 = tw_step

                # For the j-loop, compute:
                # a_addr = y + (base + j) * 16
                # b_addr = y + (base + j + half) * 16
                # tw_addr = tw + (j * tw_step) * 16

                # We need to save b somewhere. Let's use %rbp.

                # I'll restructure the whole butterfly section.

                .L_j_done:
                .L_block_done:
            decq %rcx
            incq %rax
            jmp .L_block_loop
        .L_block_loop_done:

        # Next stage
        incq %r11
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

.L_done_n1:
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

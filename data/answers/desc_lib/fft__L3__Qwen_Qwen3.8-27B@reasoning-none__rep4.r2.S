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
    # We iterate k from 1 to log2(n)
    # For each stage, m = 2^k
    # We have n/m blocks, each of size m
    # Within each block, we do m/2 butterflies

    movq %rbx, %rax       # number of stages
    .L_stage_loop:
        testq %rax, %rax
        jz .L_stages_done

        decq %rax          # now rax = k-1, k goes from log2(n) down to 1
        movq %rax, %r11
        shlq %r11, %r8     # r8 = 2^(k-1) ... wait, we want m = 2^k
        # Actually let's do it differently. Let k be the stage number from 1 to log2(n)
        # Let's restart this part

    # Let me rewrite the butterfly stages more carefully.
    # k = 1, 2, ..., log2(n)
    # m = 2^k
    # half = m / 2
    # tw_step = n / m = n / 2^k

    movq %rbx, %rax        # rax = log2(n)
    .L_stage_loop2:
        testq %rax, %rax
        jz .L_stages_done

        decq %rax          # rax = k - 1
        movq %rax, %r11
        movq $1, %r8
        shlq %r11, %r8     # r8 = 2^(k-1) ... no, we want m = 2^k
        # Hmm, let's just use k directly. Let's restart with a cleaner approach.

    # Restart butterfly stages
    movq %rbx, %rax        # rax = log2(n), we'll count down
    .L_butterfly:
        testq %rax, %rax
        jz .L_stages_done

        decq %rax          # rax = k-1 where k was the current stage (1-indexed from bottom)
        # Actually, let's think: if log2(n) = L, we do stages k=1 to k=L
        # m_k = 2^k
        # Let's just loop k from 1 to L

        # I'll use a different register strategy. Let me redo this entirely.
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
